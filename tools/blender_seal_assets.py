"""Seal Spire (World 1 zone 10) painted family, exported as SealPaint.

The empyreal sanctum at the summit of World 1: white marble and gold terraces
floating on a cloud sea, spires wearing golden seal rings, pale gold banners,
small floating temples, the Seal Spire landmark (the tallest structure in World
1), the sanctum rotunda's columns and braziers, and the Ascension Gate with its
golden seal.

Coordinates are studs with Z up and the display front toward -Y. Ground pivots
sit at the origin; floating pieces put the pivot on their walking deck and hang
below it. Geometry helpers come from blender_meridian_assets.py.

    blender -b --python-exit-code 1 --python tools/export_world_art.py -- SealPaint
"""

import math

from mathutils import Euler, Vector

from blender_meridian_assets import (
    arc_points,
    ball,
    band_ring,
    box,
    capped_mass,
    column,
    dome,
    mesh,
    octahedron,
    place,
    rock,
    slab,
    spandrel,
    studded_box,
    studded_quad,
)
from blender_field_assets import _loft

# Palette from the design brief: smoke-marble floor 6A6470, marble E9E4EC, gold
# D8B65C, seal glow F6E7A8 and sky haze CFE3F5. No rose-red anywhere.
MARBLE = ("E9E4EC", "DCD6E2", "F3F0F6", "D2CBD9")
MARBLE_DEEP = "BDB5C6"
SMOKE, SMOKE_DARK, SMOKE_LIGHT = "6A6470", "524C59", "857E8B"
GOLD, GOLD_DARK, GOLD_LIGHT = "D8B65C", "A8873A", "F0D68A"
GOLD_RING = (GOLD_DARK, GOLD, GOLD_LIGHT, GOLD_DARK)
SEAL_GLOW = "F6E7A8"
CLOUD = ("F4F6FA", "E6ECF4", "D3DEEB", "C1D0E2")
BANNER, BANNER_EDGE = "EDDDA4", "F8F1DC"


# ── Clouds ──────────────────────────────────────────────────────────────────


def _puff(name, x, y, z, rx, ry, h, angle=0):
    """A squared, softly stepped cloud puff: shaded underside, bright crown."""
    rock(
        name,
        x,
        y,
        z,
        rx,
        ry,
        ((0, 0.72), (h * 0.22, 0.98), (h * 0.58, 1.0), (h * 0.86, 0.82), (h, 0.5)),
        [(CLOUD[3], CLOUD[2]), (CLOUD[2], CLOUD[1], CLOUD[2]), (CLOUD[1], CLOUD[0]), (CLOUD[0],)],
        top=CLOUD[0],
        angle=angle,
    )


def _cloud_bank():
    """32-stud cloud bank segment along X; the low front spills toward -Y."""
    for i, (x, y, z, rx, ry, h, a) in enumerate(
        (
            (-11.0, 3.0, -3.0, 9.0, 7.5, 17.0, 8),
            (2.0, 4.5, -3.0, 10.0, 7.8, 21.0, -6),
            (13.0, 2.5, -3.0, 8.5, 7.0, 15.0, 14),
            (-4.0, -2.0, -2.5, 8.0, 6.0, 11.5, -10),
            (9.0, -2.6, -2.5, 7.2, 5.6, 10.0, 4),
            (-14.5, -4.0, -2.0, 5.5, 4.8, 7.0, 20),
            (1.5, -6.8, -1.6, 6.5, 4.0, 5.4, -4),
            (14.0, -6.4, -1.6, 4.8, 3.6, 4.6, 12),
            (-8.5, -7.2, -1.4, 4.4, 3.4, 4.0, 0),
        )
    ):
        _puff(f"Cloud puff {i + 1}", x, y, z, rx, ry, h, a)


def _cloud_raft():
    """A broad flat raft for the cloud sea below the terraces."""
    for i, (x, y, z, rx, ry, h, a) in enumerate(
        (
            (0, 0, -4.0, 20.0, 15.0, 7.0, 0),
            (-14.0, 6.0, -3.0, 11.0, 8.0, 8.5, 12),
            (13.0, -5.0, -3.0, 12.0, 8.5, 9.0, -8),
            (4.0, 9.0, -2.5, 9.0, 6.0, 6.5, 20),
            (-6.0, -9.0, -2.5, 9.0, 5.5, 5.5, -16),
        )
    ):
        _puff(f"Cloud puff {i + 1}", x, y, z, rx, ry, h, a)


# ── Floating marble terraces ────────────────────────────────────────────────


def _terrace_ridge():
    """A floating marble terrace. Pivot on the deck; the underside tapers to a keel."""
    x0, x1, y0, y1 = -12.0, 12.0, -10.0, 10.0
    studded_box("Marble terrace course", x0, x1, y0, y1, -6.0, -1.4, MARBLE[1], faces="FBLR")
    studded_box("Gold terrace band", x0 - 0.2, x1 + 0.2, y0 - 0.2, y1 + 0.2, -1.4, -0.6, GOLD, faces="FBLR", pitch=0.16)
    studded_box(
        "Marble terrace deck", x0 - 0.5, x1 + 0.5, y0 - 0.5, y1 + 0.5, -0.6, 0.0, MARBLE[2],
        top=MARBLE[0], faces="FBLRT", pitch=0.16, top_pitch=1.0,
    )
    z = -6.0
    for inset, h, color in ((2.0, 5.0, MARBLE[3]), (5.0, 5.0, MARBLE_DEEP), (8.0, 5.0, SMOKE_LIGHT)):
        studded_box("Marble keel tier", x0 + inset, x1 - inset, y0 + inset * 0.8, y1 - inset * 0.8, z - h, z, color, faces="FBLRD")
        z -= h
    # The deck overhang and each tier need an underside when seen from below.
    studded_quad("Marble terrace soffit", (x0, y1, -6.0), (x1 - x0, 0, 0), (0, y0 - y1, 0), MARBLE[3], 1.0)


# ── Spires, banners and temples ─────────────────────────────────────────────


def _medallion(name, x, y, z, r, normal_yaw, depth=0.35):
    """A sun-disc medallion facing outward at yaw (degrees from -Y)."""
    disc = column(name, 0, 0, 0, r, r, depth, 12, (GOLD, GOLD_LIGHT), top=GOLD_LIGHT, bottom=GOLD_DARK)
    place(disc, (x, y, z), (90, 0, normal_yaw))
    core = column(name + " core", 0, 0, 0, r * 0.45, r * 0.45, depth + 0.15, 8, (SEAL_GLOW,), top=SEAL_GLOW)
    place(core, (x, y, z), (90, 0, normal_yaw))
    for k in range(8):
        a = math.tau * k / 8
        ray = box(name + " ray", 0, 0, 0, 0.32, depth * 0.6, r * 0.55, GOLD_LIGHT)
        # Rays sit on the disc rim, radiating in the medallion's plane.
        local = Vector((math.cos(a) * r * 0.98, 0, math.sin(a) * r * 0.98))
        frame = Euler((0, math.pi / 2 - a, math.radians(normal_yaw)), "XYZ")
        ray.rotation_euler = frame
        ray.location = Vector((x, y, z)) + Euler((0, 0, math.radians(normal_yaw)), "XYZ").to_matrix() @ local


def _seal_ring(name, z, half, depth=0.9):
    box(name, 0, 0, z, 2 * half + 0.5, 2 * half + 0.5, depth, GOLD_DARK, top=GOLD_LIGHT, front=GOLD)
    for k in range(4):
        yaw = 90 * k
        a = math.radians(yaw)
        reach = half + 0.3
        _medallion(name + " medallion", reach * math.sin(a), -reach * math.cos(a), z + depth / 2, 0.95, yaw)


def _seal_spire():
    box("Marble stone plinth", 0, 0, 0, 6.4, 6.4, 1.4, MARBLE[3], top=MARBLE[1])
    box("Gold plinth band", 0, 0, 1.4, 5.4, 5.4, 0.5, GOLD_DARK, top=GOLD)
    column("Marble stone shaft", 0, 0, 1.9, 2.55, 1.6, 34.0, 4, (MARBLE[0], MARBLE[1], MARBLE[2], MARBLE[3]),
           turn=math.pi / 4, top=GOLD)
    for z in (9.0, 21.0, 31.0):
        half = (2.55 - (2.55 - 1.6) * (z - 1.9) / 34.0) / math.sqrt(2)
        _seal_ring("Gold seal ring", z, half)
    column("Gold pyramidion", 0, 0, 35.9, 1.25, 0.05, 4.2, 4, (GOLD, GOLD_LIGHT, GOLD_DARK, GOLD), turn=math.pi / 4)
    band_ring("Gold crown seal", 1.7, 0.36, 0.36, 18, GOLD_RING, (0, 0, 41.8), (90, 0, 0))
    ball("Seal glow orb", 0, 0, 41.8, 0.8, 8, (SEAL_GLOW, "FFF6D2"))


def _banner():
    """Pale gold banner. Pivot at the top of its crossbar; cloth hangs to -12."""
    column("Gold crossbar", -2.8, 0, -0.25, 0.22, 0.22, 5.6, 8, (GOLD, GOLD_LIGHT), rot=(0, 90, 0))
    for side in (-1, 1):
        octahedron("Gold finial", side * 3.0, 0, -0.25, 0.32, (GOLD_LIGHT, GOLD))
    slab("Banner cloth", [(0.0, -0.6), (-1.7, -0.6), (-1.7, -12.0), (0.0, -10.2), (1.7, -12.0), (1.7, -0.6)],
         -0.1, 0.1, BANNER, BANNER_EDGE)
    for side in (-1, 1):
        box("Banner cloth hem", side * 1.45, 0, -11.2, 0.3, 0.26, 10.4, BANNER_EDGE)
    box("Gold banner band", 0, 0, -2.0, 3.3, 0.28, 0.4, GOLD)
    _medallion("Gold banner sun", 0, -0.16, -4.6, 0.95, 0, depth=0.12)


def _floating_temple():
    """A small tholos on a floating marble keel. Pivot on its deck."""
    column("Marble stone deck", 0, 0, -1.4, 7.6, 7.6, 1.4, 16, (MARBLE[0], MARBLE[1]), top=MARBLE[2], bottom=MARBLE[3])
    column("Gold deck band", 0, 0, -1.1, 7.75, 7.75, 0.5, 16, (GOLD, GOLD_LIGHT))
    rock(
        "Marble stone keel",
        0, 0, -9.5, 6.6, 6.2,
        ((0, 0.12), (3.0, 0.5), (6.0, 0.86), (8.1, 1.0)),
        [(SMOKE_LIGHT, MARBLE_DEEP), (MARBLE_DEEP, MARBLE[3]), (MARBLE[3], MARBLE[1])],
        top=MARBLE[1],
    )
    column("Marble stone step", 0, 0, 0, 6.4, 6.0, 0.8, 16, (MARBLE[1], MARBLE[2]), top=MARBLE[0])
    for k in range(8):
        a = math.tau * k / 8 + math.pi / 8
        x, y = 4.9 * math.cos(a), 4.9 * math.sin(a)
        box("Gold column base", x, y, 0.8, 1.3, 1.3, 0.5, GOLD_DARK, top=GOLD)
        column("Marble column shaft", x, y, 1.3, 0.55, 0.48, 6.6, 8, (MARBLE[0], MARBLE[2], MARBLE[1]))
        box("Gold column capital", x, y, 7.9, 1.4, 1.4, 0.55, GOLD, top=GOLD_LIGHT)
    band_ring("Marble stone entablature", 5.0, 1.9, 1.3, 16, (MARBLE[3], MARBLE[0], MARBLE[2], MARBLE[1]), (0, 0, 9.1))
    band_ring("Gold frieze ring", 5.05, 2.05, 0.4, 16, GOLD_RING, (0, 0, 8.9))
    dome("Gold temple dome", 0, 0, 9.7, 5.2, 5.2, 3.8, 16, 5,
         lambda j, k: (GOLD, GOLD_LIGHT)[k % 2] if j < 4 else GOLD_LIGHT, 0, 84)
    column("Gold lantern", 0, 0, 13.3, 0.9, 0.7, 1.4, 8, (GOLD, GOLD_DARK), top=GOLD_LIGHT)
    band_ring("Gold lantern seal", 1.2, 0.26, 0.26, 14, GOLD_RING, (0, 0, 16.0), (90, 0, 0))
    ball("Seal glow orb", 0, 0, 16.0, 0.55, 8, (SEAL_GLOW,))
    for i, (x, y, rx, ry, h) in enumerate(((-3.5, 2.0, 5.0, 4.0, 3.6), (3.6, -1.5, 4.6, 3.6, 3.2), (0.5, 4.2, 3.8, 3.0, 2.8))):
        _puff(f"Cloud puff {i + 1}", x, y, -6.2 - i * 0.8, rx, ry, h, 15 * i)


def _spire_landmark():
    """The Seal Spire: stepped marble terraces, three seal rings and a sun crown. 170 studs."""
    z = 0.0
    for name, half, h, body, band in (
        ("Marble stone terrace", 18.0, 6.0, MARBLE[1], GOLD),
        ("Marble stone terrace", 13.0, 6.0, MARBLE[0], GOLD),
        ("Marble stone terrace", 9.0, 5.0, MARBLE[3], GOLD_DARK),
    ):
        box(name, 0, 0, z, 2 * half, 2 * half, h - 0.6, body, top=MARBLE[2])
        box("Gold terrace band", 0, 0, z + h - 0.6, 2 * half + 0.3, 2 * half + 0.3, 0.6, band, top=MARBLE[2])
        z += h
    # Lower shaft: square, with recessed gold-framed panels on each face.
    box("Marble stone shaft", 0, 0, z, 12.0, 12.0, 43.0, MARBLE[0], top=MARBLE[1])
    for k in range(4):
        yaw = 90 * k
        a = math.radians(yaw)
        for dx in (-3.0, 0.0, 3.0):
            panel = box("Marble stone panel", 0, 0, 0, 2.0, 0.3, 34.0, MARBLE[3], top=GOLD)
            panel.rotation_euler = Euler((0, 0, a), "XYZ")
            off = Euler((0, 0, a), "XYZ").to_matrix() @ Vector((dx, -6.05, 0))
            panel.location = (off.x, off.y, z + 4.5)
            rail = box("Gold panel rail", 0, 0, 0, 0.28, 0.32, 34.0, GOLD)
            rail.rotation_euler = Euler((0, 0, a), "XYZ")
            off = Euler((0, 0, a), "XYZ").to_matrix() @ Vector((dx + 1.15, -6.1, 0))
            rail.location = (off.x, off.y, z + 4.5)
    z += 43.0
    box("Gold seal ring", 0, 0, z, 13.6, 13.6, 2.4, GOLD_DARK, top=GOLD_LIGHT, front=GOLD)
    for k in range(4):
        yaw = 90 * k
        a = math.radians(yaw)
        _medallion("Gold seal medallion", 7.0 * math.sin(a), -7.0 * math.cos(a), z + 1.2, 3.0, yaw, depth=0.6)
    z += 2.4
    # Middle shaft: octagonal and tapering, with gold bands.
    column("Marble stone tower", 0, 0, z, 6.2, 5.2, 44.0, 8, (MARBLE[0], MARBLE[2], MARBLE[1], MARBLE[2]), top=GOLD)
    for k, dz in enumerate((14.0, 29.0)):
        r = 6.2 - 1.0 * dz / 44
        column("Gold tower band", 0, 0, z + dz, r + 0.3, r + 0.28, 1.0, 8, (GOLD, GOLD_LIGHT, GOLD_DARK))
    z += 44.0
    column("Gold seal ring", 0, 0, z, 6.6, 6.6, 2.2, 8, (GOLD_DARK, GOLD, GOLD_LIGHT), top=GOLD_LIGHT)
    for k in range(4):
        yaw = 90 * k + 45
        a = math.radians(yaw)
        reach = 6.6 * math.cos(math.pi / 8) + 0.05
        _medallion("Gold seal medallion", reach * math.sin(a), -reach * math.cos(a), z + 1.1, 2.2, yaw, depth=0.5)
    z += 2.2
    # Open lantern: eight slim columns round a glowing seal core.
    column("Seal glow core", 0, 0, z, 2.6, 2.6, 15.0, 8, (SEAL_GLOW, "FFF4CC"), top=SEAL_GLOW)
    for k in range(8):
        a = math.tau * k / 8 + math.pi / 8
        column("Marble lantern column", 4.6 * math.cos(a), 4.6 * math.sin(a), z, 0.6, 0.5, 15.0, 8, (MARBLE[0], MARBLE[2]))
    lantern = z + 7.5
    band_ring("Gold halo seal ring", 9.0, 1.4, 1.2, 40, GOLD_RING, (0, 0, lantern), (90, 0, 0))
    band_ring("Gold gimbal seal ring", 8.2, 1.1, 1.0, 40, GOLD_RING, (0, 0, lantern), (90, 0, 90))
    z += 15.0
    column("Gold lantern cornice", 0, 0, z, 5.6, 5.9, 1.4, 8, (GOLD, GOLD_LIGHT), top=GOLD_LIGHT)
    z += 1.4
    column("Gold spire cone", 0, 0, z, 4.6, 0.3, 37.0, 8, (GOLD, GOLD_LIGHT, GOLD_DARK, GOLD_LIGHT))
    for dz in (8.0, 20.0):
        r = 4.6 - 4.3 * dz / 37 + 0.25
        column("Gold cone band", 0, 0, z + dz, r, r - 0.15, 0.8, 8, (GOLD_DARK, GOLD))
    crown = z + 40.0
    _medallion("Gold sun crown", 0, 0, crown, 3.4, 0, depth=0.8)
    _medallion("Gold sun crown back", 0, 0.8, crown, 3.4, 180, depth=0.8)
    octahedron("Gold crown star", 0, 0, crown + 5.6, 1.1, (GOLD_LIGHT, GOLD), h=2.4)


# ── Ascension Gate and its seal ─────────────────────────────────────────────

GATE_HALF, GATE_SPRING, GATE_RADIUS = 14.4, 40.0, 18.4


def _ascension_pier(side):
    x0, x1 = sorted((side * GATE_HALF, side * (GATE_HALF + 10.0)))
    xc = (x0 + x1) / 2
    box("Gold pier foundation", xc, 0, 0, 11.0, 10.2, 1.6, GOLD_DARK, top=GOLD)
    box("Marble stone plinth", xc, 0, 1.6, 10.6, 9.6, 3.0, MARBLE[3], top=MARBLE[1])
    box("Marble stone pier", xc, 0, 4.6, 10.0, 9.0, 32.6, MARBLE[0], top=MARBLE[1])
    for face in (-1, 1):
        y = face * 4.55
        for dx in (-2.8, 2.8):
            box("Gold pilaster flute", xc + dx, y, 6.0, 0.55, 0.3, 29.0, GOLD)
        _medallion("Gold pier sun", xc, y + face * 0.05, 27.0, 2.0, 0 if face < 0 else 180, depth=0.4)
        _medallion("Gold pier sun", xc, y + face * 0.05, 14.0, 1.5, 0 if face < 0 else 180, depth=0.4)
    box("Gold capital", xc, 0, 37.2, 11.2, 10.0, 1.4, GOLD, top=GOLD_LIGHT, front=GOLD_LIGHT)
    box("Marble stone impost", xc, 0, 38.6, 11.6, 10.2, 1.4, MARBLE[2], top=MARBLE[0])


def _ascension_gate():
    for side in (-1, 1):
        _ascension_pier(side)
    band_ring(
        "Gold arch ring",
        (GATE_HALF + GATE_RADIUS) / 2,
        GATE_RADIUS - GATE_HALF,
        8.4,
        17,
        lambda k: (GOLD_DARK, GOLD if k % 2 else GOLD_LIGHT, GOLD_LIGHT, GOLD_DARK),
        (0, 0, GATE_SPRING),
        (90, 0, 0),
        arc=(0, 180),
    )
    for side in (-1, 1):
        spandrel("Marble stone spandrel", side, GATE_HALF + 10.0, GATE_SPRING, GATE_RADIUS - 0.1, 58.4, -3.9, 3.9, MARBLE[1])
    box("Marble stone frieze", 0, 0, 58.4, 50.4, 9.2, 6.6, MARBLE[0], top=MARBLE[1])
    for face in (-1, 1):
        box("Gold frieze plate", 0, face * 4.64, 59.6, 22.0, 0.12, 4.4, GOLD_DARK)
        for side in (-1, 1):
            _medallion("Gold frieze sun", side * 18.0, face * 4.6, 61.7, 1.6, 0 if face < 0 else 180, depth=0.3)
    box("Gold cornice", 0, 0, 65.0, 52.0, 10.2, 1.6, GOLD, top=GOLD_LIGHT, front=GOLD_LIGHT)
    # Crown: a great sun disc flanked by stepped golden wings.
    box("Marble stone crown plinth", 0, 0, 66.6, 14.0, 5.0, 2.0, MARBLE[1], top=MARBLE[2])
    _medallion("Gold ascension sun", 0, -1.4, 75.4, 6.4, 0, depth=1.2)
    _medallion("Gold ascension sun back", 0, 1.4, 75.4, 6.4, 180, depth=1.2)
    for side in (-1, 1):
        for k, (dx, dz, w, h) in enumerate(((8.8, 68.6, 6.6, 3.6), (13.6, 70.0, 6.0, 3.2), (18.0, 71.4, 5.0, 2.6), (21.6, 72.8, 3.8, 2.0))):
            box("Gold wing feather", side * dx, 0, dz - 2.0 + k * 0.4, w, 2.4, h + 2.0, GOLD if k % 2 else GOLD_LIGHT,
                top=GOLD_LIGHT, rot=(0, -side * (10 + 6 * k), 0))
    octahedron("Gold crown star", 0, 0, 84.0, 1.4, (GOLD_LIGHT, GOLD), h=2.8)


def _ascension_seal():
    """The golden seal that closes the arch: two leaves and a great sun-seal disc.

    Pivot on the threshold centre; the leaves fill the 28.8-stud arch to its crown.
    """
    right = [(0.0, 0.0), (GATE_HALF, 0.0)] + arc_points(0, GATE_SPRING, GATE_HALF, 0, 90, 8)
    left = [(0.0, 0.0)] + [(-x, z) for x, z in reversed(right[1:])]
    for side in (-1, 1):
        slab("Gold seal leaf", right if side > 0 else left, -0.4, 0.4, GOLD_DARK, GOLD)
        for z0, h in ((3.0, 11.0), (16.0, 11.0), (29.0, 10.0)):
            box("Gold leaf panel", side * GATE_HALF / 2, -0.55, z0, GATE_HALF - 4.2, 0.3, h, GOLD, top=GOLD_LIGHT)
        box("Gold leaf stile", side * 0.35, -0.5, 0, 0.7, 0.4, GATE_SPRING + GATE_HALF - 0.6, GOLD_LIGHT)
    centre = 25.0
    column("Gold seal disc", 0, -0.6, centre, 9.4, 9.4, 1.0, 24, (GOLD_DARK, GOLD), top=GOLD, bottom=GOLD_DARK,
           rot=(90, 0, 0))
    band_ring("Gold seal rim", 8.7, 1.2, 0.6, 32, GOLD_RING, (0, -1.7, centre), (90, 0, 0))
    band_ring("Gold seal inner ring", 5.2, 0.7, 0.5, 24, GOLD_RING, (0, -1.7, centre), (90, 0, 0))
    _medallion("Gold seal sun", 0, -1.6, centre, 3.6, 0, depth=0.5)
    for k in range(12):
        a = math.tau * k / 12
        mark = box("Gold seal ray", 0, 0, 0, 0.5, 0.35, 1.8, GOLD_LIGHT)
        mark.rotation_euler = Euler((0, math.pi / 2 - a, 0), "XYZ")
        mark.location = (math.cos(a) * 6.3, -1.75, centre + math.sin(a) * 6.3)
    box("Gold seal bar", 0, -0.75, centre - 0.9, 2 * GATE_HALF - 1.0, 0.5, 1.8, GOLD, top=GOLD_LIGHT)


# ── Sanctum rotunda ─────────────────────────────────────────────────────────


def _brazier():
    box("Gold brazier foot", 0, 0, 0, 3.8, 3.8, 0.6, GOLD_DARK, top=GOLD)
    box("Marble stone socle", 0, 0, 0.6, 3.0, 3.0, 0.8, MARBLE[3], top=MARBLE[1])
    column("Marble stone pedestal", 0, 0, 1.4, 1.1, 0.85, 3.6, 8, (MARBLE[0], MARBLE[2], MARBLE[1]))
    column("Gold brazier collar", 0, 0, 5.0, 1.05, 1.0, 0.45, 8, (GOLD, GOLD_LIGHT))
    _loft(
        "Gold brazier bowl",
        [
            [(x, y, 5.4) for x, y, _ in _ring(0.9, 8)],
            [(x, y, 6.5) for x, y, _ in _ring(2.15, 8)],
            [(x, y, 6.95) for x, y, _ in _ring(2.3, 8)],
        ],
        [(GOLD_DARK, GOLD), (GOLD_LIGHT,)],
        bottom=GOLD_DARK,
        top=SEAL_GLOW,
    )
    for k in range(4):
        a = math.tau * k / 4 + math.pi / 8
        box("Gold bowl lug", 2.2 * math.cos(a), 2.2 * math.sin(a), 6.0, 0.6, 0.6, 1.2, GOLD_LIGHT)


def _ring(radius, sides):
    return [(radius * math.cos(math.pi / sides + k * math.tau / sides),
             radius * math.sin(math.pi / sides + k * math.tau / sides), 0) for k in range(sides)]


def _sanctum_column():
    box("Gold column plinth", 0, 0, 0, 3.6, 3.6, 0.8, GOLD_DARK, top=GOLD)
    column("Marble stone torus", 0, 0, 0.8, 1.65, 1.5, 0.7, 12, (MARBLE[1], MARBLE[2]))
    column(
        "Marble column shaft",
        0, 0, 1.5, 1.2, 1.02, 17.6, 12,
        (MARBLE[0], MARBLE[2], MARBLE[0], MARBLE[1]),
    )
    column("Gold column necking", 0, 0, 18.4, 1.12, 1.12, 0.5, 12, (GOLD, GOLD_LIGHT))
    column("Gold column capital", 0, 0, 18.9, 1.1, 1.8, 1.3, 12, (GOLD, GOLD_LIGHT, GOLD_DARK), top=GOLD_LIGHT)
    box("Marble stone abacus", 0, 0, 20.2, 3.9, 3.9, 0.9, MARBLE[1], top=MARBLE[0])


ASSETS = (
    ("SealCloudBank", _cloud_bank),
    ("SealCloudRaft", _cloud_raft),
    ("SealTerraceRidge", _terrace_ridge),
    ("SealSealSpire", _seal_spire),
    ("SealBanner", _banner),
    ("SealFloatingTemple", _floating_temple),
    ("SealSpireLandmark", _spire_landmark),
    ("SealAscensionGate", _ascension_gate),
    ("SealAscensionSeal", _ascension_seal),
    ("SealBrazier", _brazier),
    ("SealSanctumColumn", _sanctum_column),
)


def build_assets(kit):
    for name, build in ASSETS:
        kit.begin(name)
        build()
        kit.finish()
