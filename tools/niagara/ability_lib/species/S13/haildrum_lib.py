"""S13 Haildrum species hero systems (pet ability overhaul Phase 2 pilot): /Game/AbilityLib/Species/S13/.

Built with tools/niagara/ability_lib/ability_niagara.py (package 4's recipe DSL) in the S13 project copy
D:/Roblox/SuperheroPets/vfx/unreal/Ability-S13. Frame conventions as impact_lib.py: orthographic width 200 uu
(or view_width), side views put Y across and Z up, ground line z = -80. Emissive layers are white/warm so Roblox
tints them coral; dark layers are lit grey smoke and studded brick tinted with the floor colour or palette navy.

  RidgeHeave  E (Hollow roll): the eruption that rides each travelling ridge: a hot crest fountain, a glowing
              heave curtain, studded slabs and rubble kicked up, a lit dust billow rolling out both sides.
  SurfBreak   Q (Fault drum): the last corrugation breaking like surf at the far end of the lane: rubble and
              coral energy foam rise at the back, curl over the top and pitch down toward +Y, a hot lip line,
              spray streaks thrown forward, bricks falling out of the curl, a dust roll along the base.
"""

import os
import sys
from pathlib import Path

# tools/niagara/ability_lib, or SASP_ABILITY_LIB when this file runs from a copy outside the checkout.
sys.path.insert(0, os.environ.get("SASP_ABILITY_LIB") or str(Path(__file__).resolve().parents[2]))
from ability_niagara import (R, rng, num, envelope, colour, grey, size2, cone_dir)  # noqa: E402
from impact_lib import _land, _mesh_scale, ease_out  # noqa: E402

G = -80.0
WHITE = (1.0, 1.0, 1.0)
WARM = (1.0, 0.93, 0.84)

RECIPES = {}

# RidgeHeave: one heave of a racing ridge, seen side on. 0.0 s the base flashes and a curtain of hot sheet sprites
# rises to ~150 uu; 0.02 s grit streaks fountain up; 0.03 s four slabs and sixteen rubble pieces kick up and tumble
# back; 0.04-0.34 s lit dust billows roll out along the floor both ways and lift; the curtain falls by 0.6 s and the
# dust holds to the end. Played every few studs along each ridge, so a ridge reads as a moving wall of eruptions.
RECIPES["RidgeHeave"] = {
    "seed": 3101, "view_width": 240.0, "duration": 1.0, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.5, 0.9),
    "passes": ["emissive", "dark"],
    "use": "Haildrum E: ride each racing ridge (emit every 6-8 studs at the crest); tint emissive coral, dark floor colour.",
    "emitters": [
        {"name": "BaseFlash", "pass": "emissive", "shape": "glow", "bursts": [(0.0, 1)], "life": (0.22, 0.22),
         "pos": f"float3(0, 0, {num(G + 8)})",
         "size": size2([(0, 0.5), (0.3, 1.0), (1, 1.1)], 150, 150),
         "color": colour([(0, WHITE)], envelope(0.05, 0.3, 0.9))},
        {"name": "Curtain", "pass": "emissive", "shape": "soft", "gpu": True, "bursts": [(0.0, 120)], "life": (0.5, 0.62),
         "spawn": [("Particles.Lane", "float", rng(5, -1.0, 1.0)), ("Particles.Reach", "float", rng(6, 0.35, 1.0))],
         "pos": f"float3(0, 0, {num(G)})",
         "update": [("Particles.Position", "position",
                     f"float3(0, Particles.Lane * 46.0, {num(G)} + 150.0 * Particles.Reach * {ease_out('Particles.NormalizedAge', 2.4)})")],
         "size": size2([(0, 1.0), (1, 0.55)], 10.0, 18.0, k=11),
         "color": colour([(0, WHITE), (1, WARM)], envelope(0.04, 0.45, 0.85))},
        {"name": "Grit", "pass": "emissive", "shape": "streak", "gpu": True, "bursts": [(0.02, 46)], "life": (0.3, 0.55),
         "align": "velocity",
         "pos": f"float3(0, {rng(4, -40, 40)}, {num(G + 4)})",
         "vel": f"{cone_dir(7, 'z', 24)} * {rng(9, 380, 640)}", "gravity": -900, "drag": 1.1,
         "size": size2([(0, 1.0), (1, 0.3)], 3.0, 5.0, stretch=(18, 40)),
         "color": colour([(0, WHITE), (1, WARM)], envelope(0.02, 0.6))},
        {"name": "Slabs", "pass": "dark", "render": "mesh", "mesh": "SM_StudSlab", "gpu": True,
         "bursts": [(0.03, 4)], "life": (0.95, 1.0),
         "pos": f"float3(0, {rng(4, -30, 30)}, {num(G + 4)})",
         "vel": f"{cone_dir(7, 'z', 18)} * {rng(9, 300, 430)}", "gravity": -980, "drag": 1.4,
         "update": [_land(G + 4)], "tumble": (140, 360),
         "scale": _mesh_scale(0.38, 0.55, 12),
         "color": colour([(0, grey(0.82))], "1.0")},
        {"name": "Rubble", "pass": "dark", "render": "mesh", "mesh": "SM_Rubble", "gpu": True,
         "bursts": [(0.03, 16)], "life": (0.8, 1.0),
         "pos": f"float3(0, {rng(4, -40, 40)}, {num(G + 4)})",
         "vel": f"{cone_dir(7, 'z', 36)} * {rng(9, 240, 520)}", "gravity": -980, "drag": 1.5,
         "update": [_land(G + 3)], "tumble": (300, 900),
         "scale": _mesh_scale(0.3, 0.6, 13),
         "color": colour([(0, grey(0.72))], "1.0")},
        {"name": "Billow", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 260, "window": (0.04, 0.34),
         "life": (0.55, 0.66),
         "pos": f"float3(0, {rng(4, -44, 44)}, {num(G + 6)})",
         "vel": f"float3({rng(5, -20, 20)}, sign({R(6)} - 0.5) * {rng(7, 60, 150)}, {rng(8, 30, 110)})",
         "drag": 2.6, "curl": (50.0, 0.02), "spin": 35,
         "size": size2([(0, 0.4), (0.6, 0.9), (1, 1.0)], 30, 54),
         "color": colour([(0, grey(0.6))], envelope(0.12, 0.55, 0.85))},
    ],
}

# SurfBreak: the far-end break, side on, travelling to +Y. Foam rides a curl: up the back, over the top at ~0.5 s,
# pitching down the face by 1.0 s. A hot lip line traces the crest. Spray streaks leave the lip toward +Y from
# 0.35 s. Bricks thrown up the back fall out of the curl. Lit dust rolls along the base and outlives the foam.
_curl_t = "Particles.NormalizedAge"
_theta = f"(3.14159 * (0.12 + 1.25 * {ease_out(_curl_t, 1.6)}) + Particles.Phase)"
RECIPES["SurfBreak"] = {
    "seed": 3203, "view_width": 320.0, "duration": 1.6, "layout": "volume", "frames": 64, "view": "side", "pivot": (0.3, 0.9),
    # t05 (designer fixes, 29 Nov): foam spawned over 0-0.55 s so it fills the arc, longer lip, slower bricks and spray.
    # Framing: 320 uu, camera +10 uu along +Y and +42 uu up (ground at v 0.88); t04 was 400 uu at (58, 68).
    "frame_offset": (10.0, 42.0),
    "passes": ["emissive", "dark"],
    "use": "Haildrum Q: the last wave breaking like surf at the lane end; directional (+U = the lane direction). The crest stands 142 uu above the ground in the 320 uu cell (44% of the cell height), so pass studs = 104 (3.25x the default 32) for a crest ~46 studs above the ground.",
    "emitters": [
        {"name": "Foam", "pass": "emissive", "shape": "soft", "gpu": True, "rate": 520, "window": (0.0, 0.55), "life": (0.85, 1.1),
         "spawn": [("Particles.Phase", "float", rng(5, -1.1, 0.35)), ("Particles.Radius", "float", rng(6, 46.0, 72.0)),
                   ("Particles.Lag", "float", rng(7, -24.0, 24.0))],
         "pos": f"float3(0, -60, {num(G)})",
         "update": [("Particles.Position", "position",
                     f"float3(0, -60.0 + 95.0 * Particles.NormalizedAge + Particles.Lag - Particles.Radius * sin({_theta}),"
                     f" {num(G)} + Particles.Radius * (1.0 - cos({_theta})) * 0.95)")],
         "size": size2([(0, 0.7), (0.4, 1.0), (1, 0.6)], 12.0, 22.0, k=12),
         "color": colour([(0, WHITE), (0.7, WARM)], envelope(0.06, 0.62, 0.85))},
        {"name": "Lip", "pass": "emissive", "shape": "glow", "gpu": True, "rate": 420, "window": (0.15, 0.95), "life": (0.55, 0.75),
         "pos": f"float3(0, -40.0 + 120.0 * saturate(Emitter.Age / 1.0) + {rng(4, -10, 10)},"
                f" {num(G)} + 128.0 * sin(3.14159 * saturate(Emitter.Age / 1.05)) + {rng(5, -6, 6)})",
         "size": size2([(0, 1.0), (1, 0.4)], 10.0, 16.0, k=13),
         "color": colour([(0, WHITE)], envelope(0.1, 0.4, 1.0))},
        {"name": "Spray", "pass": "emissive", "shape": "streak", "gpu": True, "rate": 140, "window": (0.35, 0.9),
         "life": (0.35, 0.6), "align": "velocity",
         "pos": f"float3(0, -10.0 + 80.0 * saturate((Emitter.Age - 0.35) / 0.55), {num(G)} + 120.0)",
         "vel": f"float3({rng(4, -40, 40)}, {rng(5, 160, 300)}, {rng(6, -60, 140)})", "gravity": -700, "drag": 0.9,
         "size": size2([(0, 1.0), (1, 0.3)], 3.0, 5.0, stretch=(20, 46)),
         "color": colour([(0, WHITE), (1, WARM)], envelope(0.03, 0.6))},
        {"name": "Bricks", "pass": "dark", "render": "mesh", "mesh": "SM_StudBrick", "gpu": True,
         "bursts": [(0.05, 14)], "life": (1.4, 1.55),
         "pos": f"float3({rng(4, -12, 12)}, {rng(5, -80, -40)}, {num(G + 6)})",
         "vel": f"float3({rng(6, -40, 40)}, {rng(7, 90, 200)}, {rng(8, 380, 560)})", "gravity": -980, "drag": 0.6,
         "update": [_land(G + 5)], "tumble": (200, 540),
         "scale": _mesh_scale(0.45, 0.8, 14),
         "color": colour([(0, grey(0.85))], "1.0")},
        {"name": "Roll", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "rate": 220, "window": (0.0, 0.85),
         "life": (0.6, 0.75),
         "pos": f"float3(0, -70.0 + 130.0 * saturate(Emitter.Age / 0.9) + {rng(4, -30, 30)}, {num(G + 6)})",
         "vel": f"float3({rng(5, -20, 20)}, {rng(6, 40, 140)}, {rng(7, 20, 90)})", "drag": 2.4, "curl": (55.0, 0.02), "spin": 30,
         "size": size2([(0, 0.45), (0.6, 0.9), (1, 1.0)], 34, 62),
         "color": colour([(0, grey(0.58))], envelope(0.12, 0.6, 0.85))},
        {"name": "Mist", "pass": "dark", "shape": "smoke", "lit": True, "gpu": True, "bursts": [(0.45, 18)], "life": (0.9, 1.1),
         "pos": f"float3(0, {rng(4, -10, 60)}, {num(G)} + {rng(5, 60, 120)})",
         "vel": f"float3({rng(6, -20, 20)}, {rng(7, 30, 90)}, {rng(8, -30, 10)})", "drag": 2.0, "spin": 20,
         "size": size2([(0, 0.5), (1, 1.0)], 40, 70),
         "color": colour([(0, grey(0.7))], envelope(0.15, 0.5, 0.6))},
    ],
}
