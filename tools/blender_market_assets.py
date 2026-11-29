"""Blender-authored headquarters market. Coordinates are studs, front is -Y."""

import math

from blender_field_assets import _loft, _mesh, _path
from mathutils import Vector

INK = "254157"
JADE = "168F92"
MINT = "82E7D8"
GOLD = "E3A244"
BRIGHT = "FFDA83"
CREAM = "FFF0CF"
WOOD = "AB7552"
TEAK = "78523E"


def _cut(name, silhouette, front, back, paint, edge=None):
    """An extruded die-cut emblem or strip, profiled in X/Z and visible from both sides."""
    outline = list(silhouette)
    area = sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(outline, outline[1:] + outline[:1]))
    if area < 0:
        outline.reverse()
    n = len(outline)
    vertices = [(x, y, z) for y in (front, back) for x, z in outline]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    colors = [paint, edge or paint]
    for i in range(n):
        j = (i + 1) % n
        faces.append((j, i, i + n, j + n))
        colors.append(edge or paint)
    return _mesh(name, vertices, faces, colors)


def _rectangle(x, y, z, w, d, cut):
    a, b = w / 2, d / 2
    c = min(cut, a * 0.75, b * 0.75)
    return [
        (x + u, y + v, z)
        for u, v in (
            (-a + c, -b),
            (a - c, -b),
            (a, -b + c),
            (a, b - c),
            (a - c, b),
            (-a + c, b),
            (-a, b - c),
            (-a, -b + c),
        )
    ]


def _cabinet(name, x, y, levels):
    rings = [_rectangle(x, y, z, w, d, corner) for z, w, d, corner, _ in levels]
    return _loft(
        name, rings, [(c,) for _, _, _, _, c in levels[1:]], bottom=levels[0][-1], top=levels[-1][-1]
    )


def _turn(name, center, axis, shape, bands, sides=14, shiny=None):
    """Turn a profile around any axis. One optional silvery facet catches light."""
    direction = Vector(axis).normalized()
    seed = Vector((1, 0, 0)) if abs(direction.x) < 0.88 else Vector((0, 1, 0))
    u = (seed - direction * seed.dot(direction)).normalized()
    v = direction.cross(u)
    anchor = Vector(center)
    rings = []
    for depth, radius in shape:
        rings.append(
            [
                tuple(
                    anchor
                    + direction * depth
                    + radius * (u * math.cos(i * math.tau / sides) + v * math.sin(i * math.tau / sides))
                )
                for i in range(sides)
            ]
        )
    paints = [
        tuple(shiny if shiny and j == 2 and 0 < i < len(bands) - 1 else color for j in range(sides))
        for i, color in enumerate(bands)
    ]
    return _loft(name, rings, paints)


def _edge(name, points, radius, paint):
    return _path(name, points, [radius] * len(points), (paint,), 6)


def _star(name, x, z, y, r, color, stretch=1, points=4):
    outline = []
    for j in range(points * 2):
        a = math.pi / 2 + math.pi * j / points
        rr = r * (1 if j % 2 == 0 else 0.32)
        outline.append((x + rr * math.cos(a), z + stretch * rr * math.sin(a)))
    return _cut(name, outline, y - 0.07, y + 0.06, color)


def _gem(name, x, y, z, r, h, colors):
    angles = [2 * math.pi * k / 7 - 0.28 for k in range(7)]
    rings = [
        [(x + radius * math.cos(a), y + radius * math.sin(a), z + level * h) for a in angles]
        for level, radius in ((0, r * 0.08), (0.34, r * 0.99), (0.70, r), (1, r * 0.11))
    ]
    return _loft(name, rings, [colors, colors, colors[1:] + colors[:1]])


def _scallop(name, x, z, w, y, color, accent):
    outline = [
        (x - w / 2, z),
        (x + w / 2, z),
        (x + w / 2, z - 0.35),
        (x + w * 0.38, z - 0.67),
        (x + w * 0.18, z - 0.88),
        (x - w * 0.15, z - 0.88),
        (x - w * 0.39, z - 0.71),
        (x - w / 2, z - 0.4),
    ]
    _cut(name, outline, y - 0.085, y + 0.12, color)
    _cut(
        "Gold needle stitch",
        [(x - 0.24, z - 0.52), (x + 0.24, z - 0.52), (x + 0.20, z - 0.59), (x - 0.20, z - 0.59)],
        y - 0.10,
        y - 0.089,
        accent,
    )


def _striped_awning(theme, color, pale):
    width = 17.2
    stripe = width / 9
    # Trail canvas stretches over a swept porch. The potion roof has a rounder
    # barrel section with a tall rear eave and a double row of cotton scallops.
    profile = ((-5.42, 7.56), (-4.48, 8.20), (-2.45, 8.86), (-0.12, 9.16), (2.30, 9.21), (4.65, 9.56))
    if theme == "potions":
        profile = ((-5.42, 7.56), (-4.89, 8.32), (-3.46, 9.04), (-1.2, 9.66), (1.5, 10.05), (4.65, 9.79))
    for i in range(9):
        left = -width / 2 + i * stripe
        right = left + stripe
        tone = (color, pale)[i % 2]
        ring = [(y, z) for y, z in profile] + [(y, z - 0.17) for y, z in reversed(profile)]
        n = len(ring)
        pts = [(x, y, z) for x in (left, right) for y, z in ring]
        faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
        for k in range(n):
            j = (k + 1) % n
            faces.append((j, k, k + n, j + n))
        _mesh("Tailored awning stripe", pts, faces, [tone] * len(faces))
        _scallop(
            "Canvas scallop",
            (left + right) / 2,
            7.55,
            stripe - 0.025,
            -5.41,
            tone,
            CREAM if i % 2 == 0 else GOLD,
        )
    for side in (-1, 1):
        _edge("Piped canvas seam", [(side * width / 2, y, z - 0.02) for y, z in profile], 0.11, CREAM)


def _aura_awning():
    def octagon(z, w, d, cut):
        return _rectangle(0, -0.5, z, w, d, cut)

    rings = [
        octagon(7.39, 16.5, 9.45, 0.98),
        octagon(7.71, 17.1, 10.3, 1.26),
        octagon(8.02, 17.3, 10.46, 1.32),
        octagon(9.40, 12.35, 7.12, 1.78),
        octagon(10.02, 5.8, 3.6, 1.02),
        octagon(10.21, 5.64, 3.5, 1.03),
    ]
    _loft(
        "Faceted silk pavilion",
        rings,
        [
            ("685391",),
            (BRIGHT,),
            ("B597DF", "8D75BC", "A58CD8", "8D75BC"),
            ("C5AFEC", "A58CD8"),
            (GOLD,),
        ],
        top="B9A0DC",
    )
    for i in range(7):
        _cut(
            "Silk valance point",
            [(i * 1.84 - 6.4, 7.47), (i * 1.84 - 4.78, 7.47), (i * 1.84 - 5.60, 6.75)],
            -5.32,
            -5.15,
            "A78ECF" if i % 2 else "E3C6EF",
        )


def _chassis(theme, trim, shadow, light):
    # The counter and back wall match the original walkable stall's collision footprint.
    _cabinet(
        "Lacquered counter cabinet",
        0,
        -2,
        [
            (0, 13.48, 4.27, 0.36, INK),
            (0.26, 14.15, 4.58, 0.48, INK),
            (0.49, 13.82, 4.53, 0.49, GOLD),
            (2.85, 13.9, 4.56, 0.53, trim),
            (3.05, 14.74, 5.12, 0.58, shadow),
            (3.22, 14.95, 5.27, 0.61, BRIGHT),
            (3.51, 14.95, 5.27, 0.61, CREAM),
        ],
    )
    _cabinet(
        "Painted backboard",
        0,
        4.12,
        [
            (0, 14.2, 0.72, 0.19, shadow),
            (0.38, 14.2, 0.79, 0.18, GOLD),
            (5.98, 14.0, 0.72, 0.17, shadow),
            (6.31, 14.22, 0.96, 0.21, light),
        ],
    )
    _cabinet(
        "Display shelf", 0, 2.93, [(3.5, 12.85, 2.50, 0.23, WOOD), (3.74, 12.99, 2.56, 0.25, CREAM)]
    )
    for side in (-1, 1):
        _cabinet(
            "Carved post",
            side * 7.04,
            2.93,
            [
                (0, 1.2, 1.15, 0.17, INK),
                (0.53, 1.2, 1.15, 0.17, GOLD),
                (1.0, 0.88, 0.94, 0.16, shadow),
                (7.50, 0.8, 0.85, 0.14, WOOD),
                (7.68, 1.1, 1.14, 0.18, GOLD),
                (8.95, 1.13, 1.1, 0.18, trim),
                (9.20, 1.29, 1.32, 0.24, BRIGHT),
            ],
        )
        _edge(
            "Bent awning bracket",
            [
                (side * 7.04, 2.92, 6.15),
                (side * 7.04, 2.3, 6.75),
                (side * 7.04, -0.22, 7.51),
                (side * 7.04, -4.58, 7.71),
            ],
            0.20,
            GOLD,
        )
        _cut(
            "Inset apron corner",
            [
                (side * 6.32, 0.75),
                (side * 6.32, 2.69),
                (side * 5.08, 2.69),
                (side * 5.25, 2.44),
                (side * 5.93, 2.34),
                (side * 5.93, 0.75),
            ],
            -4.31,
            -4.24,
            light,
        )
        _star("Cabinet pin", side * 5.25, 1.65, -4.38, 0.36, BRIGHT)
    # Native lettering is attached in Studio to this raised, high-contrast fascia.
    _cut(
        "Gilded category frame",
        [(-5.75, 6.72), (-5.48, 6.04), (5.48, 6.04), (5.75, 6.72), (5.54, 7.49), (-5.54, 7.49)],
        -5.67,
        -5.32,
        BRIGHT,
        GOLD,
    )
    if theme == "auras":
        _aura_awning()
    else:
        _striped_awning(theme, trim, light)


def _spool(x, y, z, diameter, depth, paint, axis):
    radius = diameter / 2
    shape = [
        (depth * t, radius * r)
        for t, r in (
            (0, 0.90),
            (0.06, 1),
            (0.16, 0.95),
            (0.19, 0.69),
            (0.78, 0.69),
            (0.82, 0.96),
            (0.93, 1),
            (1, 0.89),
        )
    ]
    _turn("Ribbon spool", (x, y, z), axis, shape, [GOLD, BRIGHT, GOLD, paint, WOOD, BRIGHT, GOLD], 12)
    center = Vector((x, y, z)) + Vector(axis).normalized() * depth
    _turn("Stamped reel button", center, axis, [(0, 0.38 * radius), (0.11, 0.35 * radius)], [INK], 10)


def _ribbon(name, path, widths, front, tone, gleam):
    # A traced ribbon has a folded top edge and a reverse-colored swallowtail.
    upper = [(x, z + w / 2) for (x, z), w in zip(path, widths, strict=True)]
    lower = [(x, z - w / 2) for (x, z), w in zip(path, widths, strict=True)]
    _cut(name, upper + list(reversed(lower)), front, front + 0.22, tone, gleam)


def _trail():
    _chassis("trails", "D35D49", "973E40", "FFC087")
    for i, c in enumerate(("F78369", "5CC4BB", "FFC95F")):
        _spool((i - 1) * 3.9, -1.42, 4.23, 1.49, 0.98, c, (0, -1, 0.02))
        _ribbon(
            "Cut ribbon sample",
            [((i - 1) * 3.9 - 0.36, 3.85), ((i - 1) * 3.9 + 0.13, 3.75), ((i - 1) * 3.9 + 0.72, 3.59)],
            [0.36, 0.4, 0.32],
            -2.50,
            c,
            BRIGHT,
        )
    _spool(-2.0, 1.65, 12.45, 3.85, 1.55, "ED8667", (0, -1, 0.06))
    for j, (tone, trim) in enumerate((("FF9C69", "BF624B"), ("72DACE", "3DA998"), ("FCCA67", "D69A43"))):
        shift = 0.52 * j
        _ribbon(
            "Flying trail streamer",
            [
                (-2.0, 12.16 + shift),
                (-0.55, 12.40 + shift),
                (0.67, 13.66 + shift),
                (2.06, 13.75 + shift),
                (3.48, 13.09 + shift),
                (4.94, 13.50 + shift),
            ],
            [0.52, 0.62, 0.65, 0.61, 0.55, 0.04],
            -0.01 + j * 0.08,
            tone,
            trim,
        )
    _edge(
        "Roof spindle stand", [(-2.2, 2.17, 9.28), (-2.43, 2.12, 10.5), (-2.0, 1.51, 12.42)], 0.34, GOLD
    )
    for j, tone in enumerate(("F68B76", "70D4B9", "F2C25B")):
        x = (j - 1) * 2.48
        _cut(
            "Woven apron chevron",
            [
                (x - 1.25, 2.16),
                (x + 0.05, 2.16),
                (x + 1.1, 1.61),
                (x + 0.05, 1.04),
                (x - 1.25, 1.04),
                (x - 0.11, 1.61),
            ],
            -4.35,
            -4.27,
            tone,
        )


def _hoop(name, center, r, tube, turn, color, vertical=1):
    x, y, z = center
    angle = math.radians(turn)
    rings = []
    major = 20
    minor = 5
    horizontal = Vector((math.cos(angle), math.sin(angle), 0))
    axis = Vector((-math.sin(angle), math.cos(angle), 0))
    for j in range(major):
        a = j * math.tau / major
        outward = horizontal * math.cos(a) + Vector((0, 0, math.sin(a)))
        p = Vector((x, y, z)) + r * (horizontal * math.cos(a) + Vector((0, 0, vertical * math.sin(a))))
        rings.extend(
            [
                tuple(
                    p
                    + tube
                    * (outward * math.cos(k * math.tau / minor) + axis * math.sin(k * math.tau / minor))
                )
                for k in range(minor)
            ]
        )
    faces = []
    for j in range(major):
        for k in range(minor):
            a = j * minor + k
            b = j * minor + (k + 1) % minor
            c = ((j + 1) % major) * minor + (k + 1) % minor
            d = ((j + 1) % major) * minor + k
            faces.append((a, b, c, d))
    return _mesh(name, rings, faces, [color] * len(faces))


def _aura():
    _chassis("auras", "8665B3", "59457B", "D5B1E9")
    _turn(
        "Observatory footing",
        (0, 1.20, 9.44),
        (0, 0, 1),
        [(0, 1.55), (0.33, 1.53), (0.65, 1.12), (1.21, 0.69)],
        [GOLD, BRIGHT, "6F5A9B"],
        12,
    )
    _hoop("Tuned brass gimbal", (0, 1.09, 12.77), 2.82, 0.24, 0, GOLD)
    _hoop("Tilted opal meridian", (0, 1.09, 12.77), 2.37, 0.13, 54, "BAE9EA")
    _gem("Suspended lens", 0, 1.09, 10.92, 1.04, 3.64, ("9AECDF", "C6FBF2", "85D3ED", "ABD3FA"))
    for j, colors in enumerate(
        (("E1A5DC", "FFDFE9", "D098E3"), ("7EDACF", "CBF4DC", "84C7DC"), ("FFCB71", "FFF0AC", "E5A059"))
    ):
        x = (j - 1) * 3.8
        h = 1.53 if j != 1 else 2.05
        _turn(
            "Cut gem pedestal",
            (x, -2.1, 3.51),
            (0, 0, 1),
            [(0, 0.91), (0.15, 0.98), (0.43, 0.74)],
            [INK, BRIGHT],
            9,
        )
        _gem("Gem specimen", x, -2.1, 3.89, 0.70, h, colors)
    for side in (-1, 1):
        _edge("Hanging star chain", [(side * 7.06, -3.8, 7.75), (side * 7.06, -3.8, 6.56)], 0.07, GOLD)
        _star("Hanging opal star", side * 7.06, 6.11, -3.85, 0.49, BRIGHT, 1.26)
    _hoop("Apron cartouche", (0, -4.38, 1.63), 0.99, 0.09, 0, BRIGHT, 0.86)
    _star("Apron lens star", 0, 1.63, -4.52, 0.73, "D7C9FF")


def _flask(label, x, y, z, s, profile, liquid):
    profiles = (
        (
            (0, 0.37),
            (0.08, 0.49),
            (0.39, 0.58),
            (0.74, 0.51),
            (1.0, 0.24),
            (1.20, 0.22),
            (1.24, 0.29),
            (1.35, 0.28),
        ),
        (
            (0, 0.45),
            (0.10, 0.61),
            (0.24, 0.65),
            (0.76, 0.49),
            (1.01, 0.22),
            (1.35, 0.19),
            (1.39, 0.29),
            (1.50, 0.28),
        ),
        (
            (0, 0.25),
            (0.08, 0.44),
            (0.43, 0.58),
            (0.68, 0.56),
            (0.91, 0.27),
            (1.07, 0.19),
            (1.13, 0.27),
            (1.24, 0.26),
        ),
    )
    rings = profiles[profile]
    shapes = [(a * s, b * s) for a, b in rings]
    sides = 7 if s < 1 else 9 if s < 2 else 12
    _turn(
        label,
        (x, y, z),
        (0, 0, 1),
        shapes,
        ["A8D9DC", liquid, liquid, "C2EEEB", "D6F5EC", "8DC6CF", "D7F7EE"],
        sides,
        "E0FAEF",
    )
    last, rad = rings[-1]
    _turn(
        "Cork stopper",
        (x, y, z + last * s),
        (0, 0, 1),
        [(0, rad * 0.76 * s), (0.21 * s, rad * 0.8 * s), (0.25 * s, rad * 0.68 * s)],
        ["B47C50", "E4B97B"],
        6 if s < 2 else 8,
    )
    _cut(
        "Bottle label",
        [
            (x - 0.22 * s, z + 0.41 * s),
            (x, z + 0.25 * s),
            (x + 0.22 * s, z + 0.41 * s),
            (x, z + 0.59 * s),
        ],
        y - 0.585 * s,
        y - 0.56 * s,
        CREAM,
        GOLD,
    )


def _potions():
    _chassis("potions", "288E86", "236B70", "A2DDBA")
    _flask("Rooftop elixir flask", 0, 1.4, 9.72, 3.53, 0, "7CCFB4")
    for i, (tone, s) in enumerate((("F79475", 1.52), ("87D7BA", 1.48), ("BE9BDD", 1.65))):
        _flask("Shelf elixir", (i - 1) * 3.82, -2.1, 3.51, s, i, tone)
    _cabinet("Apothecary rack", 0, 2.56, [(3.72, 9.7, 2.30, 0.16, TEAK), (4.13, 9.7, 2.30, 0.16, WOOD)])
    for j in range(4):
        _flask(
            "Reserve phial",
            (j - 1.5) * 2.0,
            2.57,
            4.12,
            0.87,
            1,
            ("FFAD84", "A4D5B4", "D9AAE1", "95D7EB")[j],
        )
    for side in (-1, 1):
        _cut(
            "Apothecary leaf",
            [
                (side * 0.12, 1.02),
                (side * 1.25, 1.24),
                (side * 2.08, 2.27),
                (side * 1.32, 2.22),
                (side * 0.57, 1.84),
            ],
            -4.35,
            -4.27,
            "A9E5BC",
        )


def _departure():
    for side in (-1, 1):
        x = side * 17.45
        _cabinet(
            "Gate limestone pylon",
            x,
            0,
            [
                (0, 6.70, 8.70, 0.75, INK),
                (0.47, 6.90, 8.75, 0.75, INK),
                (1.04, 6.86, 8.67, 0.72, GOLD),
                (1.62, 6.25, 7.98, 0.59, CREAM),
                (4.72, 5.96, 7.54, 0.62, "E5CDA5"),
                (4.99, 5.95, 7.45, 0.62, BRIGHT),
                (15.80, 5.39, 6.50, 0.72, "EAD6AE"),
                (16.65, 6.18, 7.22, 0.83, CREAM),
                (17.26, 6.93, 7.69, 0.89, INK),
                (18.55, 7.24, 7.83, 0.93, JADE),
                (18.85, 7.4, 7.93, 0.97, BRIGHT),
            ],
        )
        _cut(
            "Tall glazed wayfinder",
            [
                (x - 1.5, 3.75),
                (x - 1.50, 13.95),
                (x, 15.6),
                (x + 1.50, 13.95),
                (x + 1.50, 3.75),
                (x, 2.74),
            ],
            -3.97,
            -3.54,
            JADE,
            "267F7A",
        )
        _star("Pier compass glint", x, 10.3, -4.05, 1.12, CREAM, 2.55)
        _edge("Pennant mast", [(x, 1.05, 18.33), (x, 1.05, 26.57)], 0.17, GOLD)
        _cut(
            "Forked silk pennant",
            [
                (x, 25.85),
                (x + side * 2.33, 25.75),
                (x + side * 4.73, 26.14),
                (x + side * 3.98, 24.76),
                (x + side * 4.72, 23.54),
                (x + side * 2.01, 23.17),
                (x, 23.34),
            ],
            0.90,
            1.12,
            "49BBAA",
            JADE,
        )
    outline = [
        (-20.9, 18.40),
        (-14.13, 17.13),
        (-9.05, 19.35),
        (9.05, 19.35),
        (14.13, 17.13),
        (20.9, 18.40),
        (20.70, 21.66),
        (15.48, 22.43),
        (8.50, 22.13),
        (0, 23.30),
        (-8.5, 22.13),
        (-15.48, 22.43),
        (-20.70, 21.66),
    ]
    _cut("Bridge of scalloped enamel", outline, -3.08, 3.08, INK, "34556B")
    for side in (-1, 1):
        for j, (extent, top) in enumerate(((18.5, 24.69), (15.3, 25.68), (12.9, 26.56))):
            _cut(
                "Gilded wing feather",
                [
                    (side * 3.0, 22.3 + j * 0.65),
                    (side * (extent - 2.4), top - 0.90),
                    (side * extent, top + 1.2),
                    (side * (extent - 3.65), top + 0.42),
                    (side * 3.3, 24.62 + j * 0.55),
                ],
                -1.22 - j * 0.13,
                1.32,
                ("4CB8A8", JADE, BRIGHT)[j],
                (JADE, INK, GOLD)[j],
            )
    _turn(
        "Brass compass bezel",
        (0, 0.57, 26.0),
        (0, -1, 0),
        [(0, 3.45), (0.35, 4.27), (0.82, 4.29), (1.07, 4.07), (1.13, 3.64), (1.16, 3.61)],
        [INK, GOLD, BRIGHT, GOLD, JADE],
        24,
    )
    _star("Eight-point star", 0, 26, -0.70, 3.36, CREAM, 1, 8)
    _cut("North needle", [(0, 28.97), (0.70, 26.08), (0, 25.85), (-0.59, 26.15)], -0.87, -0.77, GOLD)
    _turn("Pin", (0, -0.9, 26), (0, -1, 0), [(0, 0.44), (0.16, 0.40)], [CREAM], 12)


def _showcase(bat):
    tone, shade, rim = ("6E62A1", "4A487D", "AACCEF") if bat else ("348E9B", "286B80", "8DE4D7")
    _cabinet(
        "Exhibition plinth",
        0,
        0,
        [
            (0, 5.7, 4.3, 0.58, INK),
            (0.26, 5.91, 4.4, 0.64, INK),
            (0.44, 5.91, 4.4, 0.64, GOLD),
            (0.64, 5.47, 4.10, 0.61, CREAM),
            (1.43, 4.28, 3.2, 0.45, shade),
            (1.64, 4.71, 3.57, 0.51, BRIGHT),
        ],
    )
    _cabinet(
        "Satin foil package",
        0,
        0,
        [
            (1.58, 4.90, 0.54, 0.13, shade),
            (1.93, 4.90, 0.55, 0.13, rim),
            (2.35, 4.42, 1.11, 0.23, shade),
            (3.12, 4.55, 1.32, 0.24, tone),
            (6.87, 4.51, 1.31, 0.24, tone),
            (7.58, 4.37, 1.07, 0.21, rim),
            (7.94, 4.91, 0.56, 0.13, shade),
            (8.33, 4.91, 0.55, 0.13, rim),
        ],
    )
    for j in range(9):
        x = (j - 4) * 0.48
        _cut(
            "Crimped foil seal",
            [(x - 0.07, 7.95), (x + 0.07, 7.95), (x + 0.07, 8.26), (x - 0.07, 8.26)],
            -0.293,
            -0.268,
            CREAM if j % 3 == 0 else rim,
        )
    for side in (-1, 1):
        _cut(
            "Metallic burst",
            [(side * 0.22, 4.72), (side * 2.15, 6.01), (side * 2.16, 6.72)],
            -0.67,
            -0.61,
            rim,
        )
        _cut(
            "Metallic burst",
            [(side * 0.15, 4.54), (side * 2.14, 3.61), (side * 2.16, 3.21)],
            -0.67,
            -0.61,
            rim,
        )
    _turn(
        "Gold portrait setting",
        (0, -0.69, 4.91),
        (0, -1, 0),
        [(0, 1.78), (0.08, 1.92), (0.15, 1.84), (0.18, 1.71)],
        [GOLD, BRIGHT, shade],
        16,
    )
    if bat:
        for s in (-1, 1):
            _cut(
                "Echowing scalloped wing",
                [
                    (s * 0.20, 5.32),
                    (s * 0.81, 5.73),
                    (s * 1.90, 5.91),
                    (s * 1.60, 5.09),
                    (s * 1.35, 5.17),
                    (s * 1.07, 4.71),
                    (s * 0.83, 4.83),
                    (s * 0.43, 4.37),
                ],
                -1.01,
                -0.84,
                "A5A6E3",
                "574E8B",
            )
        _cut(
            "Echowing face",
            [
                (-0.67, 5.01),
                (-0.82, 6.16),
                (-0.24, 5.54),
                (0.24, 5.54),
                (0.82, 6.16),
                (0.68, 5.01),
                (0.46, 4.38),
                (0, 4.04),
                (-0.46, 4.38),
            ],
            -1.11,
            -0.86,
            "C2BDEB",
            "7765A5",
        )
    else:
        for s in (-1, 1):
            _path(
                "Fluted gold ram horn",
                [
                    (s * 0.39, -0.95, 5.58),
                    (s * 0.95, -0.95, 5.91),
                    (s * 1.41, -1.0, 5.67),
                    (s * 1.53, -1.02, 5.18),
                    (s * 1.22, -1.04, 4.89),
                    (s * 1.00, -1.11, 5.13),
                ],
                [0.28, 0.36, 0.31, 0.26, 0.16, 0.045],
                (GOLD, BRIGHT, "EB9F51"),
                7,
            )
        _cut(
            "Prismhorn mask",
            [
                (-0.66, 5.64),
                (0, 5.82),
                (0.66, 5.64),
                (0.73, 4.86),
                (0.42, 4.29),
                (0, 4.01),
                (-0.42, 4.29),
                (-0.73, 4.86),
            ],
            -1.12,
            -0.89,
            "BBAFD9",
            "8073A8",
        )
    _cut(
        "Hero domino mask",
        [
            (-0.65, 5.25),
            (0, 5.07),
            (0.65, 5.25),
            (0.47, 4.83),
            (0.12, 4.80),
            (0, 4.95),
            (-0.14, 4.8),
            (-0.5, 4.84),
        ],
        -1.21,
        -1.10,
        INK,
    )
    for s in (-1, 1):
        _cut(
            "Eye gleam",
            [(s * 0.18, 5.02), (s * 0.50, 5.09), (s * 0.43, 4.97), (s * 0.26, 4.94)],
            -1.24,
            -1.20,
            CREAM,
        )
        _star("Foil spark", s * 1.64, 6.84, -0.69, 0.22, BRIGHT, 1.24)
    _star("Foil seal star", 0, 2.72, -0.66, 0.57, BRIGHT, 0.80, 4)


def build_assets(kit):
    for name, build in (
        ("TrailRibbonStall", _trail),
        ("AuraLensStall", _aura),
        ("PotionFlaskStall", _potions),
        ("ExpeditionDepartureArch", _departure),
        ("PrismhornPackShowcase", lambda: _showcase(False)),
        ("EchowingPackShowcase", lambda: _showcase(True)),
    ):
        kit.begin(name)
        build()
        kit.finish()
