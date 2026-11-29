"""Blender fabrication kit for the pen lodge, modular enclosure and avenue lighting."""

import math
from itertools import pairwise

from blender_hub_assets import PALETTE, circular, mesh, oval, skin_rings, tube
from mathutils import Vector

PALETTE.update(
    {
        "Cedar": "AB7955",
        "Oak": "D2A276",
        "DarkOak": "735344",
        "Iron": "344C5A",
        "SlateBlue": "476D79",
        "Linen": "EAD7AD",
        "Sandstone": "CCA473",
        "MossCushion": "7EB58A",
        "GlassLight": "FFECB0",
        "RoofBase": "F2F1ED",
        "RoofLap": "DDDEDA",
        "RoofTuck": "A9AEB0",
    }
)


def plank(name, x, y, z, w, d, h, color, cut=0.12, rounding=0.025):
    w /= 2
    d /= 2
    cut = min(cut, w * 0.8, d * 0.8)
    profile = [
        (-w + cut, -d),
        (w - cut, -d),
        (w, -d + cut),
        (w, d - cut),
        (w - cut, d),
        (-w + cut, d),
        (-w, d - cut),
        (-w, -d + cut),
    ]
    chamfer = min(rounding, w * 0.24, d * 0.24, h * 0.24)
    levels = (
        ((z - h / 2, 0), (z + h / 2, 0))
        if not chamfer
        else ((z - h / 2, chamfer), (z - h / 2 + chamfer, 0), (z + h / 2 - chamfer, 0), (z + h / 2, chamfer))
    )
    loops = [[(x + px * (1 - inset / w), y + py * (1 - inset / d), sz) for px, py in profile] for sz, inset in levels]
    return skin_rings(name, loops, [color], smooth=False)


def beam(name, a, b, width, depth, color):
    start, end = Vector(a), Vector(b)
    shaft = (end - start).normalized()
    guide = Vector((0, 1, 0)) if abs(shaft.y) < 0.95 else Vector((1, 0, 0))
    across = guide.cross(shaft).normalized()
    back = shaft.cross(across).normalized()
    rings = [
        [
            tuple(p + across * (x * width * 0.5) + back * (y * depth * 0.5))
            for x, y in (
                (-0.80, -1),
                (0.80, -1),
                (1, -0.80),
                (1, 0.80),
                (0.80, 1),
                (-0.80, 1),
                (-1, 0.80),
                (-1, -0.80),
            )
        ]
        for p in (start, end)
    ]
    return skin_rings(name, rings, [color], smooth=False)


def fitting(name, anchor, axis, r, color, sides=8):
    return circular(
        name, anchor, axis, [(0, r * 0.86), (0.035, r), (0.115, r), (0.137, r * 0.76)], [color], segments=sides
    )


def gable(name, y, forward):
    outline = [(-8.37, 6.68), (8.37, 6.68), (0, 10.29)]
    if not forward:
        outline.reverse()
    loops = [[(x, d, z) for x, z in outline] for d in (y + (0.24 if forward else -0.24), y)]
    return skin_rings(name, loops, ["Petrol", "Iron"], lambda j, i: 1, smooth=False)


def resident_lodge():
    plank("Stone shoe", 0, 0.62, 0.29, 14.7, 6.9, 0.58, "Iron", 0.65, 0.07)
    plank("Cedar sill", 0, 0.62, 0.64, 14.69, 6.86, 0.36, "Cedar", 0.43, 0.055)
    for i in range(11):
        plank("Deck board", (i - 5) * 1.23, 0.62, 0.857, 1.19, 6.48, 0.17, ("Oak", "Cedar", "Oak")[i % 3], 0.07, 0.03)
    for side in (-1, 1):
        for y in (-2.1, 3.40):
            x = side * 6.24
            plank("Foot casting", x, y, 1.01, 1.22, 1.18, 0.43, "Iron", 0.20)
            beam("Cedar column", (x, y, 1.04), (x, y, 6.90), 0.83, 0.87, "Cedar")
            plank("Column shoe", x, y, 1.40, 1.01, 1.04, 0.27, "Brass", 0.15)
            plank("Post capital", x, y, 6.36, 1.12, 1.16, 0.48, "Oak", 0.13)
            beam("Knee brace", (x - side * 0.06, y, 5.08), (x - side * 1.62, y, 6.52), 0.45, 0.48, "Oak")
            if y < 0:
                fitting("Pinned mortise", (x, y - 0.47, 5.34), (0, -1, 0), 0.124, "Brass")
                fitting("Capital pin", (x, y - 0.58, 6.35), (0, -1, 0), 0.132, "Brass")
        # Low oval stitched beds sit under the eaves, clear of every rest position.
        x = side * 3.4
        oval("Dark felt bed", (x, 0.62, 1.04), (2.74, 1.95, 0.28), "Petrol")
        oval("Canvas cushion", (x, 0.62, 1.22), (2.55, 1.77, 0.27), "MossCushion")
        for step in range(10):
            a = math.tau * step / 10
            p = (x + 2.28 * math.cos(a), 0.62 + 1.54 * math.sin(a), 1.32)
            q = (x + 2.28 * math.cos(a + 0.14), 0.62 + 1.54 * math.sin(a + 0.14), 1.32)
            tube("Binding stitch", [p, q], 0.033, "Linen", 5)
    plank("Back frame", 0, 3.48, 3.66, 13.5, 0.72, 5.35, "Iron", 0.1)
    for i in range(9):
        plank(
            "Tongue and groove board",
            (i - 4) * 1.39,
            3.08,
            3.72,
            1.35,
            0.18,
            5.01,
            ("Cedar", "Oak", "DarkOak", "Cedar")[i % 4],
            0.045,
            0.02,
        )
    for y in (-2.1, 3.4):
        plank("Lintel", 0, y, 6.63, 14.25, 1.02, 0.68, "Iron", 0.17, 0.07)
    gable("Front pediment", -4.14, True)
    gable("Back pediment", 4.96, False)
    for y in (-4.2, 5.02):
        for s in (-1, 1):
            beam("Bargeboard", (s * 8.61, y, 6.67), (0, y, 10.36), 0.36, 0.35, "Brass")
            beam("Inner roof trim", (s * 7.58, y - 0.025, 6.75), (0, y - 0.025, 9.98), 0.13, 0.27, "Linen")
    for s in (-1, 1):
        plank("Outer eave", s * 8.41, 0.39, 6.63, 0.29, 9.43, 0.53, "Linen", 0.11)
        for j in range(5):
            y = -3.38 + j * 1.91
            beam("Rafter end", (s * 6.37, y, 6.40), (s * 8.19, y, 6.70), 0.40, 0.43, "Cedar")
    beam("Ridge casting", (0, -4.38, 10.40), (0, 5.19, 10.40), 0.56, 0.42, "Iron")
    for s in (-1, 1):
        beam("Roof brace", (s * 6.34, -4.24, 6.83), (s * 3.63, -4.24, 8.53), 0.34, 0.26, "Cedar")
    # A separate watering trough behind the resident positions, offset from the shelter.
    x, y = 9.25, -5.5
    plank("Watering trough foot", x, y, 0.30, 3.44, 6.18, 0.60, "DarkOak", 0.39, 0.05)
    for s in (-1, 1):
        plank("Trough side", x + s * 1.53, y, 0.92, 0.32, 6.05, 0.92, "Cedar", 0.11)
        plank("Trough end", x, y + s * 2.89, 0.90, 3.27, 0.33, 0.90, "Oak", 0.11)
        plank("Brass binding", x, y + s * 1.91, 0.80, 3.53, 0.21, 0.91, "Brass", 0.078, 0.021)
    plank("Water surface", x, y, 1.15, 2.85, 5.53, 0.10, "Aqua", 0.36, 0.03)
    tube(
        "Water valve",
        [
            (x + 1.58, y + 1.58, 1.06),
            (x + 1.62, y + 1.58, 1.83),
            (x + 1.40, y + 1.58, 2.06),
            (x + 0.91, y + 1.58, 2.06),
            (x + 0.78, y + 1.58, 1.87),
        ],
        0.10,
        "Brass",
        8,
    )


def roof_tile(name, quad, color):
    top = [Vector(p) for p in quad]
    if (top[1] - top[0]).cross(top[2] - top[0]).z < 0:
        top.reverse()
    pts = [tuple(v - Vector((0, 0, 0.12))) for v in top] + [tuple(v) for v in top]
    return mesh(
        name,
        pts,
        [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)],
        [color, "RoofTuck"],
        [1, 0, 1, 1, 1, 1],
    )


def lodge_roof():
    # Light neutral roofing takes the individual pen enamel as a Roblox instance tint.
    # Overlapping courses have physical stepped edges and a backing plane under the staggered joints.
    for s in (-1, 1):

        def surface(x, y, lift, side=s):
            return (side * x, y, 10.33 - 0.428 * x + lift)

        roof_tile(
            "Roof backing",
            [surface(0.025, -4.23, 0), surface(8.48, -4.23, 0), surface(8.48, 5.03, 0), surface(0.025, 5.03, 0)],
            "RoofTuck",
        )
        for course in range(4):
            inner = 0.10 + course * 2.10
            outer = inner + 2.11
            ys = (
                [-4.19, -2.35, -0.5, 1.35, 3.2, 4.99]
                if course % 2 == 0
                else [-4.19, -3.28, -1.43, 0.42, 2.27, 4.12, 4.99]
            )
            for i, (a, b) in enumerate(pairwise(ys)):
                roof_tile(
                    "Seamed roof shingle",
                    [
                        surface(inner, a + 0.018, 0.12),
                        surface(outer, a + 0.018, 0.20),
                        surface(outer, b - 0.018, 0.20),
                        surface(inner, b - 0.018, 0.12),
                    ],
                    "RoofLap" if (i + course) % 4 == 0 else "RoofBase",
                )


def rail():
    # Centered twelve-stud run along local X. Posts are separate so crossings and pen gates share one upright.
    for i, z in enumerate((1.04, 2.13)):
        beam("Chamfered timber rail", (-6, 0, z), (6, 0, z), 0.46, 0.49, "Cedar" if i == 0 else "Oak")
        for s in (-1, 1):
            plank("Rail sleeve", s * 5.33, 0, z, 0.39, 0.56, 0.51, "Iron", 0.062, 0.03)
            fitting("Sleeve rivet", (s * 5.33, -0.28, z), (0, -1, 0), 0.07, "Brass", 6)


def post(gate):
    tall = 3.12 if gate else 2.76
    width = 1.12 if gate else 0.92
    plank("Foot collar", 0, 0, 0.23, width + 0.28, width + 0.28, 0.46, "Iron", 0.14, 0.045)
    plank("Mortised oak upright", 0, 0, tall * 0.52, width, width, tall, "DarkOak" if gate else "Cedar", 0.13, 0.046)
    plank("Post belt", 0, 0, tall * 0.78, width + 0.09, width + 0.09, 0.23, "Petrol", 0.12, 0.035)
    plank("Cap skirt", 0, 0, tall + 0.10, width + 0.21, width + 0.21, 0.25, "Iron", 0.15, 0.034)
    rings = []
    corners = ((-1, -0.67), (-0.67, -1), (0.67, -1), (1, -0.67), (1, 0.67), (0.67, 1), (-0.67, 1), (-1, 0.67))
    for z, r in (
        (tall + 0.19, width * 0.56),
        (tall + 0.28, width * 0.56),
        (tall + 0.43, width * 0.39),
        (tall + 0.49, width * 0.20),
    ):
        rings.append([(x * r, y * r, z) for x, y in corners])
    skin_rings("Copper weather cap", rings, ["Brass", "Gold"], lambda j, i: 1 if j >= 2 else 0, smooth=False)
    if gate:
        for s in (-1, 1):
            fitting("Gate rosette", (0, s * width * 0.51, tall * 0.79), (0, s, 0), 0.15, "Gold")


def avenue_lantern():
    # An enamel goose-neck with a caged four-sided amber globe and a cut-bottom standard.
    center = (0, 0, 0)
    circular(
        "Fluted stone base",
        center,
        (0, 0, 1),
        [(0, 1.03), (0.15, 1.13), (0.32, 1.10), (0.49, 0.83), (0.66, 0.77)],
        ["Linen", "Sandstone"],
        (1, 0, 0, 0),
        segments=8,
    )
    circular(
        "Flared iron post",
        center,
        (0, 0, 1),
        [
            (0.61, 0.60),
            (0.80, 0.65),
            (1.02, 0.47),
            (1.26, 0.40),
            (2.56, 0.31),
            (7.81, 0.25),
            (8.82, 0.26),
            (9.29, 0.34),
            (9.53, 0.18),
        ],
        ["Iron", "Brass"],
        (0, 0, 1, 0, 0, 0, 0, 1),
        segments=10,
    )
    for h, r in ((1.49, 0.42), (5.95, 0.34), (8.68, 0.34)):
        circular(
            "Shaped post collar",
            center,
            (0, 0, 1),
            [(h, r * 0.81), (h + 0.039, r), (h + 0.15, r), (h + 0.22, r * 0.80)],
            ["Brass"],
            segments=10,
        )
    tube(
        "Forged lantern bracket",
        [(0, 0.02, 8.84), (0, -0.13, 9.32), (0, -0.49, 9.63), (0, -1.02, 9.68), (0, -1.47, 9.49), (0, -1.62, 9.11)],
        0.16,
        "Iron",
        8,
    )
    tube("Scroll brace", [(0, -0.03, 8.53), (0, -0.40, 8.73), (0, -0.57, 9.12), (0, -0.79, 9.37)], 0.083, "Brass", 7)
    lamp = (0, -1.63, 0)
    circular(
        "Lantern roof",
        lamp,
        (0, 0, 1),
        [(8.63, 0.76), (8.75, 0.79), (8.86, 0.64), (9.05, 0.32), (9.22, 0.14)],
        ["Iron", "Brass"],
        (1, 0, 0, 1),
        segments=6,
    )
    circular(
        "Amber lantern panes",
        lamp,
        (0, 0, 1),
        [(7.38, 0.34), (7.52, 0.54), (8.42, 0.65), (8.64, 0.61)],
        ["GlassLight", "Gold"],
        (1, 0, 0),
        segments=6,
    )
    circular(
        "Lantern shoe",
        lamp,
        (0, 0, 1),
        [(7.22, 0.12), (7.34, 0.45), (7.50, 0.61), (7.55, 0.54)],
        ["Iron", "Brass"],
        (1, 0, 1),
        segments=6,
    )
    for j in range(6):
        t = math.tau * j / 6
        points = [
            (r * math.cos(t), -1.63 + r * math.sin(t), z) for r, z in ((0.51, 7.48), (0.64, 8.39), (0.60, 8.65))
        ]
        tube("Cage rib", points, 0.046, "Brass", 5)
    beam("Banner arm", (-0.24, 0, 8.74), (2.38, 0, 8.74), 0.19, 0.24, "Brass")
    for x in (0.54, 1.98):
        tube("Fabric loop", [(x, -0.06, 8.44), (x, -0.12, 8.72), (x, 0.04, 8.84), (x, 0.10, 8.44)], 0.049, "Linen", 6)
    # Split pennant cloth with a modeled billow, reversible ink and gilt insignia.
    outer = [(0.37, 8.46), (2.15, 8.46), (2.12, 5.68), (1.27, 6.12), (0.4, 5.68)]
    for side in (-1, 1):
        front = [(x, side * (0.065 + 0.055 * math.sin(x * 1.6)), z) for x, z in outer]
        faces = [(0, 1, 3), (1, 2, 3), (0, 3, 4)]
        if side < 0:
            faces = [tuple(reversed(f)) for f in faces]
        mesh("Woven standard", front, faces, ["Teal"], [0, 0, 0])
        badge = [
            (1.25, side * 0.155, 7.99),
            (1.79, side * 0.155, 7.45),
            (1.25, side * 0.155, 6.91),
            (0.71, side * 0.155, 7.45),
        ]
        mesh("Gilt direction diamond", badge, [(0, 1, 2, 3) if side > 0 else (3, 2, 1, 0)], ["Gold"])


def build_assets(kit):
    for name, sculpt in (
        ("ResidentLodge", resident_lodge),
        ("LodgeRoof", lodge_roof),
        ("PenRail", rail),
        ("PenPost", lambda: post(False)),
        ("PenGatePost", lambda: post(True)),
        ("AvenueLantern", avenue_lantern),
    ):
        kit.begin(name)
        sculpt()
        kit.finish()
