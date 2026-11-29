"""Original W1 field workers and guardian sculpts. All face -Y on a Z-up ground pivot."""

import math

import bpy
from blender_hub_assets import PALETTE, circular, mesh, skin_rings, sweep, tube
from mathutils import Matrix, Vector

PALETTE.update(
    {
        "JadeCoat": "297D64",
        "Moss": "7EA975",
        "Leaf": "A7C17C",
        "Brown": "73503E",
        "Verdigris": "44AF9C",
        "Clay": "A34F43",
        "Sunset": "D86F51",
        "Canvas": "E7C996",
        "Sandstone": "CCA473",
        "Glacier": "A9DAEE",
        "GlacialBlue": "607EB1",
        "MidnightBlue": "344879",
        "Porcelain": "E6DABD",
    }
)
OUTLINE = ((-0.67, -1), (0.65, -1), (1, -0.56), (1, 0.57), (0.63, 1), (-0.65, 1), (-1, 0.56), (-1, -0.57))


def armor(name, levels, color, edge=None):
    """Mold hard and soft contours using tapered eight-corner control sections (x,y,z,rx,ry)."""
    rings = [[(x + u * rx, y + v * ry, z) for u, v in OUTLINE] for x, y, z, rx, ry in levels]
    colors = [color, edge] if edge else [color]
    return skin_rings(name, rings, colors, lambda j, i: int(bool(edge) and j == len(levels) - 2), smooth=False)


def applique(name, outline, y, thickness, fill, edge=None):
    """A convex or concave plate in the frontal plane with a contrasting chamfered rim."""
    pts = list(outline)
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
    if area < 0:
        pts.reverse()
    cx = sum(x for x, z in pts) / len(pts)
    cz = sum(z for x, z in pts) / len(pts)
    rings = [
        [(cx + (x - cx) * s, d, cz + (z - cz) * s) for x, z in pts]
        for s, d in ((0.94, y + thickness), (1, y + 0.02), (0.93, y - 0.045))
    ]
    return skin_rings(name, rings, [fill, edge or fill], lambda j, i: 1 if j == 1 else 0, smooth=False)


def amulet(name, x, y, z, r, fill, edge):
    return circular(
        name, (x, y, z), (0, -1, 0), [(0, r * 0.89), (0.04, r), (0.095, r * 0.89)], [fill, edge], (1, 0), segments=10
    )


def tube_rows(name, coords, color, n=7):
    return sweep(name, [(*p, r, r) for p, r in coords], [color], n, True)


def boot_and_leg(s, wide, stride, coat, shell, boss):
    x = s * wide
    y = stride * s
    armor(
        "Beveled boot",
        [
            (x, y - 0.14, 0, 0.36, 0.50),
            (x, y - 0.17, 0.11, 0.41, 0.56),
            (x, y - 0.12, 0.31, 0.38, 0.51),
            (x, y, 0.52, 0.28, 0.34),
        ],
        "Ink",
        "Graphite",
    )
    armor(
        "Shin",
        [
            (x, y, 0.40, 0.25, 0.29),
            (x * 0.99, y + 0.025, 0.92, 0.30, 0.31),
            (x * 0.96, y, 1.34, 0.29, 0.32),
            (x * 0.91, y + 0.015, 1.65, 0.30, 0.33),
        ],
        coat,
    )
    applique(
        "Shin guard",
        [(x - 0.21, 0.46), (x - 0.26, 1.06), (x - 0.10, 1.21), (x + 0.22, 1.15), (x + 0.25, 0.66), (x + 0.10, 0.42)],
        y - 0.31,
        0.075,
        shell,
        coat,
    )
    if boss:
        applique(
            "Heel stripe",
            [(x - 0.25, 0.27), (x + 0.26, 0.27), (x + 0.24, 0.33), (x - 0.24, 0.35)],
            y - 0.60,
            0.026,
            "Gold",
        )


def cloth_panel(name, outline, y, fold, fill, shade):
    # A bent hem and raised vertical seam split the two tails even from behind.
    midx = sum(x for x, z in outline) / len(outline)
    midz = sum(z for x, z in outline) / len(outline)
    pts = [(x, y + 0.05 * (z - midz), z) for x, z in outline] + [(midx, y + fold, midz)]
    n = len(outline)
    pts += [(x, d + 0.055, z) for x, d, z in pts]
    faces = []
    ids = []
    for i in range(n):
        j = (i + 1) % n
        faces.extend(((i, j, n), (i + n + 1, n + n + 1, j + n + 1), (i, i + n + 1, j + n + 1, j)))
        ids.extend((i % 3 == 1, 0, 1))
    return mesh(name, pts, faces, [fill, shade], ids)


def sleeve(s, shoulder, hand, coat, pad, mitt, boss):
    sx, sy, sz = shoulder
    hx, hy, hz = hand
    elbow = (s * (abs(sx) + 0.23), (sy + hy) / 2 + 0.09, (sz + hz) / 2 + 0.05)
    sweep(
        "Sleeve", [(sx, sy, sz, 0.28, 0.32), (*elbow, 0.30, 0.27), (hx, hy, hz + 0.16, 0.22, 0.24)], [coat], 7, True
    )
    armor(
        "Pauldron",
        [
            (sx, sy, sz - 0.20, 0.35, 0.34),
            (sx, sy, sz + 0.01, 0.43, 0.41),
            (sx - 0.07 * s, sy, sz + 0.20, 0.32, 0.34),
            (sx - 0.11 * s, sy, sz + 0.26, 0.18, 0.20),
        ],
        pad,
    )
    armor(
        "Glove",
        [
            (hx, hy, hz - 0.21, 0.23, 0.24),
            (hx, hy - 0.02, hz - 0.01, 0.28, 0.28),
            (hx, hy + 0.01, hz + 0.27, 0.26, 0.25),
        ],
        mitt,
    )
    if boss:
        applique(
            "Knuckle band",
            [(hx - 0.21, hz - 0.01), (hx + 0.21, hz - 0.01), (hx + 0.22, hz + 0.09), (hx - 0.19, hz + 0.12)],
            hy - 0.27,
            0.045,
            "Silver",
            mitt,
        )


def visor(x, y, z, w, eyes):
    applique(
        "Face visor",
        [
            (x - w, z + 0.16),
            (x - 0.53 * w, z + 0.23),
            (x + 0.78 * w, z + 0.20),
            (x + w, z + 0.08),
            (x + 0.85 * w, z - 0.16),
            (x - 0.71 * w, z - 0.21),
            (x - w, z - 0.08),
        ],
        y,
        0.11,
        "Ink",
        "Graphite",
    )
    for s in (-1, 1):
        px = x + s * w * 0.51
        applique(
            "Inlaid optic",
            [
                (px - 0.21 * w, z + 0.015 + s * 0.027),
                (px + 0.19 * w, z + 0.015 - s * 0.027),
                (px + 0.19 * w, z + 0.095 - s * 0.027),
                (px - 0.21 * w, z + 0.095 + s * 0.027),
            ],
            y - 0.062,
            0.019,
            eyes,
        )


def dial(name, x, y, z, r, boss):
    case = circular(
        name,
        (x, y, z),
        (0, -1, 0),
        [(0, 0.91 * r), (0.055, r), (0.12, r), (0.16, 0.83 * r)],
        ["Brass", "Chalk"],
        (0, 0, 1),
        segments=16 if boss else 10,
    )
    case.data.polygons[-1].material_index = 1
    # The tilted red hand and three large graduation marks read on the court approach.
    aperture = y - 0.18
    for a in (-56, 0, 56):
        angle = math.radians(a)
        tube(
            "Gauge tick",
            [
                (x + 0.65 * r * math.sin(angle), aperture, z + 0.65 * r * math.cos(angle)),
                (x + 0.77 * r * math.sin(angle), aperture, z + 0.77 * r * math.cos(angle)),
            ],
            0.026,
            "Ink",
            4,
        )
    tube(
        "Gauge pointer",
        [(x - 0.16 * r, aperture - 0.02, z - 0.16 * r), (x + 0.49 * r, aperture - 0.02, z + 0.49 * r)],
        0.043,
        "Clay",
        5,
    )


def yard(boss, variant=0):
    wide = 0.63 if boss else 0.51
    for s in (-1, 1):
        boot_and_leg(s, wide, 0.16, "Petrol", "Porcelain", boss)
    armor(
        "Ceramic chest housing",
        [
            (0, 0, 1.59, 0.73, 0.45),
            (0, 0, 1.80, 0.86, 0.53),
            (0, 0.04, 2.86, 1.06, 0.55),
            (0, 0.03, 3.25, 0.95, 0.48),
            (0, 0.04, 3.39, 0.71, 0.38),
        ],
        "Teal",
        "Porcelain",
    )
    armor("Tool belt", [(0, 0, 1.61, 0.76, 0.47), (0, 0, 1.82, 0.86, 0.52), (0, 0, 1.90, 0.83, 0.50)], "Ink", "Brass")
    head = 0.12 if boss else 0
    armor(
        "Offset ceramic head",
        [
            (head, 0, 3.23, 0.48, 0.39),
            (head, -0.04, 3.40, 0.63, 0.50),
            (head, -0.04, 4.07, 0.71, 0.54),
            (head, 0, 4.31, 0.57, 0.43),
        ],
        "Porcelain",
    )
    armor(
        "Short cap visor",
        [(head, -0.07, 4.02, 0.75, 0.60), (head, -0.07, 4.17, 0.76, 0.62), (head, -0.03, 4.38, 0.53, 0.41)],
        "Petrol",
        "Teal",
    )
    visor(head, -0.584, 3.76, 0.61, "Gold")
    for s in (-1, 1):
        hx = s * (1.40 if boss else 1.18)
        hy = -0.30 if s < 0 else -0.43
        hz = 1.98 if s < 0 else 2.13
        if boss and s > 0:
            hx, hy, hz = 1.15, -0.97, 2.57
        sleeve(s, (s * 0.91, 0.03, 3.04), (hx, hy, hz), "Petrol", "Porcelain", "Ink", boss)
        armor(
            "Shock cuff",
            [
                (hx, hy, hz - 0.18, 0.30, 0.32),
                (hx, hy, hz - 0.05, 0.39, 0.39),
                (hx + 0.04 * s, hy + 0.07, hz + 0.39, 0.41, 0.39),
                (hx + 0.04 * s, hy + 0.08, hz + 0.55, 0.32, 0.31),
            ],
            "Porcelain",
            "Brass",
        )
        if boss:
            applique(
                "Piston face",
                [
                    (hx - 0.26, hz - 0.05),
                    (hx + 0.27, hz - 0.05),
                    (hx + 0.31, hz + 0.35),
                    (hx + 0.17, hz + 0.43),
                    (hx - 0.26, hz + 0.39),
                ],
                hy - 0.40,
                0.09,
                "Teal",
                "Petrol",
            )
    if boss:
        # A short counterweighted shoulder beam and one raised servo distinguish the factory foreman.
        for s in (-1, 1):
            armor(
                "Pressure shoulders",
                [
                    (s * 1.01, 0.05, 3.0, 0.45, 0.46),
                    (s * 1.04, 0.05, 3.16, 0.50, 0.52),
                    (s * 1.0, 0.09, 3.42, 0.44, 0.46),
                    (s * 0.91, 0.13, 3.50, 0.28, 0.33),
                ],
                "Porcelain",
                "Teal",
            )
            tube_rows(
                "Steam feed",
                [((s * 0.62, 0.20, 3.49), 0.072), ((s * 0.81, 0.07, 3.65), 0.080), ((s * 1.07, 0.04, 3.52), 0.068)],
                "Brass",
                7,
            )
        amulet("Gauge monocle", head + 0.26, -0.65, 3.81, 0.246, "Brass", "Ink")
        amulet("Pressure glass", head + 0.26, -0.76, 3.81, 0.163, "Aqua", "Teal")
        applique(
            "Cap lamp bracket",
            [(head - 0.48, 4.26), (head - 0.30, 4.25), (head - 0.19, 4.62), (head - 0.38, 4.63)],
            -0.13,
            0.22,
            "Ink",
            "Brass",
        )
        amulet("Headlamp", head - 0.31, -0.23, 4.57, 0.16, "Chalk", "Gold")
        dial("Chest pressure gauge", -0.13, -0.59, 2.60, 0.52, True)
        for i in range(3):
            applique(
                "Vent louver",
                [(0.46, 2.35 + i * 0.15), (0.75, 2.37 + i * 0.15), (0.73, 2.45 + i * 0.15), (0.47, 2.43 + i * 0.15)],
                -0.55,
                0.055,
                "Ink",
            )
        tube_rows(
            "Rear pressure return",
            [((-0.57, 0.32, 3.08), 0.092), ((-0.75, 0.51, 3.52), 0.092), ((-0.65, 0.43, 3.83), 0.085)],
            "Brass",
            7,
        )
    elif variant == 1:
        applique(
            "Sweeper crescent",
            [(-1.68, 1.41), (-1.91, 1.69), (-1.81, 2.02), (-1.56, 2.21), (-1.22, 2.20), (-1.55, 1.99), (-1.66, 1.72)],
            -0.79,
            0.18,
            "Brass",
            "Porcelain",
        )
    elif variant == 2:
        applique(
            "Charge vane", [(0.80, 3.04), (1.53, 3.04), (1.37, 3.82), (0.97, 3.52)], -0.28, 0.43, "Gold", "Petrol"
        )
    else:
        applique(
            "Apron",
            [(-0.51, 2.83), (0.52, 2.83), (0.49, 2.08), (0, 1.96), (-0.49, 2.08)],
            -0.52,
            0.06,
            "Porcelain",
            "Petrol",
        )


def hood(y, z, coat, edge):
    armor(
        "Faceted cowl",
        [
            (0, y, z - 0.51, 0.36, 0.29),
            (0, y, z - 0.36, 0.62, 0.46),
            (0, y, z + 0.13, 0.71, 0.53),
            (-0.065, y + 0.05, z + 0.40, 0.61, 0.46),
            (-0.15, y + 0.13, z + 0.58, 0.16, 0.20),
        ],
        coat,
        edge,
    )
    applique(
        "Hood opening",
        [
            (-0.53, z + 0.07),
            (-0.31, z + 0.29),
            (0.11, z + 0.34),
            (0.52, z + 0.10),
            (0.46, z - 0.23),
            (0.08, z - 0.36),
            (-0.38, z - 0.27),
        ],
        y - 0.49,
        0.10,
        "Ink",
        edge,
    )
    for s in (-1, 1):
        x = s * 0.21
        applique(
            "Hood optic",
            [
                (x - 0.13, z + 0.03 + s * 0.035),
                (x + 0.13, z + 0.03 - s * 0.035),
                (x + 0.12, z + 0.11 - s * 0.035),
                (x - 0.13, z + 0.11 + s * 0.035),
            ],
            y - 0.57,
            0.027,
            "Ice",
        )


def mantle(outer, lining, boss):
    for s in (-1, 1):
        cloth_panel(
            "Split coat tail",
            [
                (s * 0.10, 2.85),
                (s * 0.84, 3.08),
                (s * 1.03, 1.90),
                (s * (1.12 if boss else 0.99), 0.89),
                (s * 0.67, 1.07),
                (s * 0.22, 0.74),
            ],
            0.52,
            0.27,
            outer,
            lining,
        )


def relay(boss):
    for s in (-1, 1):
        boot_and_leg(s, 0.46, 0.19, "Brown", "Moss", boss)
    mantle("JadeCoat", "Verdigris", boss)
    armor(
        "Keeper longcoat",
        [
            (0, 0, 1.28, 0.83, 0.44),
            (0, 0, 1.43, 0.81, 0.46),
            (0, 0, 1.88, 0.65, 0.38),
            (0, 0, 2.84, 0.82, 0.45),
            (0, 0.03, 3.21, 0.87, 0.42),
            (0, 0, 3.33, 0.55, 0.33),
        ],
        "JadeCoat",
        "Moss",
    )
    armor("Wrapped belt", [(0, -0.01, 1.78, 0.68, 0.40), (0, -0.01, 1.95, 0.68, 0.40)], "Brown")
    hood(0, 3.94, "JadeCoat", "Moss")
    for s in (-1, 1):
        sleeve(s, (s * 0.82, 0, 3.01), (s * 1.21, -0.24, 1.94 + (s + 1) * 0.11), "JadeCoat", "Leaf", "Brown", boss)
    if boss:
        applique(
            "Lantern housing",
            [(-0.51, 2.93), (0.51, 2.93), (0.59, 2.75), (0.48, 2.13), (0, 1.99), (-0.50, 2.13), (-0.59, 2.71)],
            -0.54,
            0.24,
            "Ink",
            "Brass",
        )
        applique(
            "Lantern glass",
            [(-0.35, 2.78), (0.35, 2.78), (0.32, 2.23), (0, 2.12), (-0.32, 2.23)],
            -0.62,
            0.08,
            "Gold",
            "Amber",
        )
        for x in (-0.23, 0, 0.23):
            tube("Glass mullion", [(x, -0.72, 2.20), (x, -0.72, 2.76)], 0.028, "Ink", 5)
        armor(
            "Lantern foot",
            [(0, -0.65, 2.04, 0.30, 0.17), (0, -0.66, 2.11, 0.46, 0.21), (0, -0.66, 2.19, 0.44, 0.21)],
            "Brass",
            "Gold",
        )
        armor(
            "Lantern cap",
            [(0, -0.64, 2.75, 0.41, 0.21), (0, -0.66, 2.82, 0.49, 0.24), (0, -0.61, 2.94, 0.35, 0.17)],
            "Brass",
            "Gold",
        )
        for s in (-1, 1):
            tube(
                "Hanging yoke",
                [(s * 0.39, -0.71, 2.88), (s * 0.33, -0.67, 3.07), (s * 0.16, -0.54, 3.16)],
                0.044,
                "Gold",
                7,
            )
        applique(
            "Glass reflection", [(-0.15, 2.62), (-0.04, 2.72), (0.01, 2.70), (-0.13, 2.53)], -0.77, 0.025, "Lemon"
        )
        for s in (-1, 1):
            start = (s * 0.76, 0.43, 3.20)
            end = (s * (1.52 if s < 0 else 1.41), 0.36, 4.53 if s < 0 else 4.30)
            tube_rows("Semaphore arm", [(start, 0.13), (end, 0.089)], "Brown")
            x, y, z = end
            applique(
                "Semaphore paddle",
                [
                    (x - s * 0.31, z - 0.48),
                    (x + s * 0.11, z - 0.35),
                    (x + s * 0.30, z + 0.02),
                    (x + s * 0.13, z + 0.26),
                    (x - s * 0.15, z + 0.15),
                ],
                y - 0.04,
                0.14,
                "Apricot",
                "Brass",
            )
            applique(
                "Flag band",
                [
                    (x - s * 0.19, z - 0.19),
                    (x + s * 0.16, z - 0.09),
                    (x + s * 0.23, z + 0.035),
                    (x - s * 0.145, z - 0.052),
                ],
                y - 0.112,
                0.025,
                "Chalk",
            )
    else:
        tube_rows(
            "Pack aerial",
            [((-0.48, 0.42, 2.41), 0.083), ((-0.60, 0.45, 3.84), 0.075), ((-0.67, 0.47, 4.35), 0.037)],
            "Brass",
            6,
        )
        tube_rows(
            "Relay wand",
            [((1.19, -0.23, 1.40), 0.08), ((1.29, -0.31, 2.11), 0.10), ((1.45, -0.40, 3.01), 0.07)],
            "Brown",
            6,
        )
        applique(
            "Axe vane",
            [(1.37, 2.58), (1.76, 2.76), (1.85, 3.08), (1.51, 3.00), (1.39, 3.08)],
            -0.44,
            0.11,
            "Moss",
            "Brass",
        )
        applique("Sash", [(-0.67, 2.86), (-0.50, 3.02), (0.64, 2.24), (0.56, 2.08)], -0.44, 0.04, "Sandstone")


def basin(boss):
    for s in (-1, 1):
        boot_and_leg(s, 0.53, 0.145, "Clay", "Canvas", boss)
    mantle("Clay", "Sunset", boss)
    armor(
        "Sun mantle",
        [
            (0, 0, 1.51, 0.78, 0.40),
            (0, 0, 1.78, 0.71, 0.42),
            (0, 0, 2.77, 1.00, 0.53),
            (0, 0, 3.17, 0.91, 0.45),
            (0, 0.04, 3.32, 0.63, 0.37),
        ],
        "Clay",
        "Canvas",
    )
    applique(
        "Sash from shoulder",
        [(-0.82, 3.09), (-0.50, 3.23), (0.71, 2.24), (0.54, 1.90), (0.23, 2.16)],
        -0.565,
        0.07,
        "Canvas",
        "Gold",
    )
    armor(
        "Wrapped helm",
        [
            (0, 0.03, 3.24, 0.45, 0.38),
            (0, 0.02, 3.42, 0.66, 0.46),
            (0, 0.02, 3.99, 0.66, 0.50),
            (0, 0.07, 4.28, 0.53, 0.44),
            (0, 0.12, 4.40, 0.28, 0.31),
        ],
        "Canvas",
        "Sandstone",
    )
    visor(0, -0.489, 3.83, 0.56, "Aqua")
    applique(
        "Cloth veil",
        [(-0.54, 3.73), (0.50, 3.66), (0.49, 3.37), (0.15, 3.17), (-0.44, 3.34)],
        -0.52,
        0.07,
        "Sunset",
        "Clay",
    )
    sleeve(-1, (-0.89, 0.06, 3.02), (-1.25, -0.40, 2.05), "Clay", "Canvas", "Brown", boss)
    sleeve(1, (0.86, 0.02, 3.00), (1.25, -0.40, 2.30), "Clay", "Canvas", "Brown", boss)
    amulet("Sun shield rim", -1.20, -0.61, 2.14, 0.66 if boss else 0.50, "Brass", "Brown")
    amulet("Shield color", -1.20, -0.72, 2.14, 0.53 if boss else 0.40, "Teal", "Gold")
    applique(
        "Shield azimuth", [(-1.50, 2.12), (-1.20, 2.35), (-0.91, 2.17), (-1.18, 1.94)], -0.85, 0.04, "Chalk", "Gold"
    )
    tube_rows(
        "Survey shaft",
        [((1.15, -0.14, 0.15), 0.095), ((1.28, -0.37, 2.32), 0.10), ((1.48, -0.63, 4.15), 0.085)],
        "Brown",
    )
    if boss:
        for s in (-1, 1):
            applique(
                "Solar crown",
                [
                    (s * 0.29, 4.15),
                    (s * 0.64, 4.14),
                    (s * 0.92, 4.79),
                    (s * 0.77, 4.66),
                    (s * 0.76, 5.03),
                    (s * 0.48, 4.81),
                ],
                -0.14,
                0.31,
                "Brass",
                "Gold",
            )
            hoop = [
                (s * 0.90 * math.cos(math.radians(a)), 0.17, 4.25 + 0.76 * math.sin(math.radians(a)))
                for a in range(-10, 81, 10)
            ]
            tube("Broken solar crown", hoop, 0.09, "Gold", 7)
            for a in (15, 44, 73):
                theta = math.radians(a)
                px = s * 0.9 * math.cos(theta)
                pz = 4.25 + 0.76 * math.sin(theta)
                tube_rows(
                    "Solar ray",
                    [
                        ((px, 0.17, pz), 0.073),
                        ((px + s * 0.19 * math.cos(theta), 0.16, pz + 0.20 * math.sin(theta)), 0.018),
                    ],
                    "Brass",
                    5,
                )
            applique(
                "Mantle epaulette",
                [
                    (s * 0.14, 3.21),
                    (s * 0.49, 3.59),
                    (s * 1.07, 3.36),
                    (s * 1.33, 3.12),
                    (s * 1.04, 3.01),
                    (s * 0.25, 3.12),
                ],
                -0.41,
                0.42,
                "Canvas",
                "Brass",
            )
        amulet("Staff sun dial", 1.49, -0.59, 4.23, 0.39, "Gold", "Clay")
        amulet("Staff azurite", 1.49, -0.72, 4.23, 0.19, "Aqua", "Teal")
        tube_rows(
            "Staff counterweight",
            [((1.15, -0.14, 0.05), 0.12), ((1.15, -0.14, 0.18), 0.18), ((1.17, -0.16, 0.39), 0.10)],
            "Brass",
            7,
        )
        for s in (-1, 1):
            tube_rows("Collar rays", [((s * 0.14, -0.56, 3.04), 0.036), ((s * 0.63, -0.50, 2.81), 0.045)], "Brass", 5)
    else:
        applique(
            "Flat sand scoop",
            [(1.37, 3.81), (1.65, 3.84), (1.86, 4.18), (1.83, 4.43), (1.38, 4.46), (1.29, 4.21)],
            -0.63,
            0.13,
            "Sandstone",
            "Brass",
        )


def orbit(s):
    points = []
    radius = 0.83 if s < 0 else 0.72
    for i in range(19):
        a = math.tau * i / 18
        points.append(
            (
                s * 1.35 + radius * math.cos(a),
                0.10 + s * 0.40 * math.cos(a) + 0.16 * math.sin(a),
                3.33 + radius * 1.06 * math.sin(a),
            )
        )
    tube("Free orbital ring", points, 0.064, "Aqua", 6)
    for j in (3, 9, 15):
        x, y, z = points[j]
        armor(
            "Orbital bearing",
            [(x, y, z - 0.10, 0.082, 0.08), (x, y, z, 0.106, 0.10), (x, y, z + 0.10, 0.061, 0.06)],
            "Gold",
        )


def rime(boss):
    for s in (-1, 1):
        boot_and_leg(s, 0.52, 0.14, "MidnightBlue", "GlacialBlue", boss)
    mantle("MidnightBlue", "GlacialBlue", boss)
    armor(
        "Star mantle",
        [
            (0, 0.02, 1.47, 0.83, 0.40),
            (0, 0.03, 1.65, 0.74, 0.42),
            (0, 0.03, 2.91, 0.89, 0.49),
            (0, 0.02, 3.22, 0.96, 0.44),
            (0, 0.02, 3.37, 0.63, 0.36),
        ],
        "MidnightBlue",
        "GlacialBlue",
    )
    for s in (-1, 1):
        hand = (s * (1.48 if boss else 1.19), -0.26, 2.13 + s * 0.09)
        if boss and s < 0:
            hand = (-1.56, -0.48, 2.81)
        sleeve(s, (s * 0.91, 0.03, 3.03), hand, "MidnightBlue", "Glacier", "Graphite", boss)
        applique(
            "Raised collar",
            [(s * 0.12, 3.13), (s * 0.91, 3.10), (s * 1.05, 3.41), (s * 0.61, 3.67), (s * 0.32, 3.39)],
            -0.27,
            0.30,
            "Glacier",
            "Aqua",
        )
    hood(0.04, 3.95, "GlacialBlue", "Glacier")
    if boss:
        for s in (-1, 1):
            applique(
                "Ice diadem",
                [
                    (s * 0.32, 4.22),
                    (s * 0.65, 4.05),
                    (s * 0.77, 4.37),
                    (s * 0.69, 4.57),
                    (s * 0.61, 4.39),
                    (s * 0.57, 4.65),
                ],
                -0.09,
                0.32,
                "Glacier",
                "Aqua",
            )
            applique(
                "Coat constellation",
                [(s * 0.36, 2.08), (s * 0.47, 1.98), (s * 0.37, 1.83), (s * 0.28, 1.99)],
                -0.46,
                0.05,
                "Glacier",
            )
        applique(
            "Lens helm",
            [(-0.48, 4.06), (0, 4.29), (0.48, 4.04), (0.37, 3.81), (0, 3.59), (-0.38, 3.83)],
            -0.51,
            0.11,
            "Glacier",
            "Ink",
        )
        applique("Lens slit", [(-0.32, 3.98), (0, 4.09), (0.31, 3.97), (0, 3.83)], -0.58, 0.04, "Aqua", "Teal")
        for s in (-1, 1):
            orbit(s)
        applique(
            "Pectoral star",
            [
                (0, 2.96),
                (0.10, 2.68),
                (0.39, 2.57),
                (0.10, 2.47),
                (0, 2.18),
                (-0.1, 2.47),
                (-0.38, 2.57),
                (-0.10, 2.68),
            ],
            -0.50,
            0.07,
            "Ice",
            "Aqua",
        )
    else:
        applique(
            "Survey blade",
            [(1.11, 2.20), (1.30, 2.08), (1.56, 2.60), (1.58, 3.29), (1.35, 3.08)],
            -0.51,
            0.11,
            "Glacier",
            "Aqua",
        )
        applique("Throat clasp", [(-0.20, 2.99), (0, 3.12), (0.20, 2.99), (0, 2.81)], -0.51, 0.045, "Aqua")


def build_assets(kit):
    # Each authoring rig has a different silhouette height, so normalize at export.
    # World placement can then vary individuals around a measured five-stud avatar.
    designs = (
        ("YardCustodian", yard, True, 0, 8.5),
        ("RelayMarshal", relay, True, 0, 9.3),
        ("SunwellRegent", basin, True, 0, 10.0),
        ("RimeAstronomer", rime, True, 0, 11.0),
        ("Pusher", yard, False, 0, 4.9),
        ("Sweeper", yard, False, 1, 4.9),
        ("Charger", yard, False, 2, 4.9),
        ("RelayScout", relay, False, 0, 5.2),
        ("DuneSalvager", basin, False, 0, 5.35),
        ("RimeAcolyte", rime, False, 0, 5.62),
    )
    for name, sculpt, boss, variant, height in designs:
        kit.begin(name)
        existing = set(bpy.context.scene.objects)
        if sculpt == yard:
            sculpt(boss, variant)
        else:
            sculpt(boss)
        bpy.context.view_layer.update()
        pieces = [obj for obj in bpy.context.scene.objects if obj not in existing and obj.type == "MESH"]
        corners = [obj.matrix_world @ Vector(p) for obj in pieces for p in obj.bound_box]
        bottom = min(v.z for v in corners)
        factor = height / (max(v.z for v in corners) - bottom)
        adjustment = Matrix.Scale(factor, 4) @ Matrix.Translation((0, 0, -bottom))
        for obj in pieces:
            obj.matrix_world = adjustment @ obj.matrix_world
        bpy.context.view_layer.update()
        kit.finish()
