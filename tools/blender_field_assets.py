"""Editable, flat-shaded Blender mesh library for the World 1 expedition fields.

Coordinates use studs, Z up, with the display front towards -Y. Every material,
including the darker faces of a fold, is baked into the mesh's material slots.
"""

import math

import bpy
from mathutils import Vector


def _paint(hex_color):
    name = f"Field enamel {hex_color}"
    existing = bpy.data.materials.get(name)
    if existing is not None:
        return existing
    rgb = tuple(int(hex_color[i : i + 2], 16) / 255 for i in (0, 2, 4))
    linear = tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb)
    paint = bpy.data.materials.new(name)
    paint.diffuse_color = (*linear, 1)
    paint.use_nodes = True
    shader = paint.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = paint.diffuse_color
    shader.inputs["Roughness"].default_value = 0.78
    return paint


def _mesh(name, vertices, faces, face_colors):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    slots = {}
    for polygon, color in zip(data.polygons, face_colors, strict=True):
        if color not in slots:
            slots[color] = len(data.materials)
            data.materials.append(_paint(color))
        polygon.material_index = slots[color]
        polygon.use_smooth = False
    return obj


def _loft(name, rings, colors, bottom=None, top=None):
    """Connect CCW sections. Every stratum can use its own side-face palette."""
    n = len(rings[0])
    vertices = [point for ring in rings for point in ring]
    faces = [tuple(reversed(range(n)))]
    paints = [bottom or colors[0][0]]
    for row, palette in enumerate(colors):
        for i in range(n):
            j = (i + 1) % n
            faces.append((row * n + i, row * n + j, (row + 1) * n + j, (row + 1) * n + i))
            paints.append(palette[i % len(palette)])
    faces.append(tuple(range(len(vertices) - n, len(vertices))))
    paints.append(top or colors[-1][0])
    return _mesh(name, vertices, faces, paints)


def _path(name, points, radii, colors, sides=6, turn=0):
    """Sweep a tapered polygon along a bent branch, lashing, pole or guy line."""
    points = [Vector(point) for point in points]
    tangent = (points[1] - points[0]).normalized()
    ref = Vector((1, 0, 0)) if abs(tangent.x) < 0.9 else Vector((0, 1, 0))
    rings = []
    for i, (point, radius) in enumerate(zip(points, radii, strict=True)):
        direction = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        ref = (ref - direction * ref.dot(direction)).normalized()
        across = direction.cross(ref)
        ring = []
        for k in range(sides):
            a = math.tau * k / sides + turn
            vertex = point + radius * (math.cos(a) * ref + math.sin(a) * across)
            if i == 0 and point.z == 0:
                vertex.z = 0
            ring.append(tuple(vertex))
        rings.append(ring)
    return _loft(name, rings, [colors] * (len(rings) - 1))


# A clipped and slightly asymmetric rectangle reads as molded vegetation or a
# hewn chunk of stone, while the bevels catch light independently on each face.
OUTLINE = (
    (-0.76, -1.0),
    (0.62, -1.0),
    (1.0, -0.62),
    (1.0, 0.64),
    (0.66, 1.0),
    (-0.66, 0.98),
    (-1.0, 0.53),
    (-0.98, -0.61),
)


def _section(cx, cy, z, rx, ry, angle=0, outline=OUTLINE, lift=None):
    a = math.radians(angle)
    ca, sa = math.cos(a), math.sin(a)
    return [
        (cx + rx * u * ca - ry * v * sa, cy + rx * u * sa + ry * v * ca, z + (lift[i] if lift else 0))
        for i, (u, v) in enumerate(outline)
    ]


def _canopy(name, x, y, z, rx, ry, h, yaw, dark, mid, sun):
    ring = lambda dz, ax, ay, ex=0, ey=0: _section(x + ex, y + ey, z + dz, rx * ax, ry * ay, yaw)
    rings = [
        ring(0, 0.72, 0.74),
        ring(0.19 * h, 1, 1),
        ring(0.65 * h, 0.97, 0.97, 0.08, -0.12),
        ring(h, 0.68, 0.73, -0.3, 0.26),
    ]
    _loft(
        name,
        rings,
        [(dark,), (mid, mid, dark, mid, mid, dark, mid, mid), (sun, mid, sun, sun, mid, sun, sun, mid)],
        bottom=dark,
        top=sun,
    )


def _broadleaf():
    # A forked trunk pierces the left and right crowns. The upper crown overlaps
    # their inner shoulders, leaving distinct steps visible against the skyline.
    bark = ("9F6945", "8B573D", "774B3B", "86583E", "A87349", "88563D")
    _path(
        "Twisted trunk",
        [(0, 0, 0), (-0.18, 0.09, 2.6), (0.45, 0.28, 6.2), (-0.44, 0.34, 10.7)],
        [1.58, 1.21, 1.0, 0.72],
        bark,
        7,
        0.21,
    )
    for i, (x, y) in enumerate(((-2.05, -1.15), (1.9, -1.27), (0.66, 2.05))):
        _path(
            f"Root flare {i + 1}",
            [(x, y, 0.28), (x * 0.46, y * 0.46, 0.6), (0, 0, 1.95)],
            [0.26, 0.49, 0.65],
            bark,
            5,
        )
    _path(
        "West bough", [(0.36, 0.18, 5.4), (-1.6, 0.08, 7.1), (-4.0, 0.3, 9.8)], [0.85, 0.72, 0.51], bark
    )
    _path(
        "East bough",
        [(0.37, 0.26, 6.3), (2.3, -0.55, 8.6), (3.7, -0.73, 11.0)],
        [0.86, 0.68, 0.39],
        bark,
    )
    _canopy("Lower west crown", -3.65, 0.65, 8.85, 4.2, 4.3, 4.5, 12, "297E5C", "45A461", "77C867")
    _canopy("East crown", 3.1, -0.62, 10.15, 4.6, 4.4, 4.9, -12, "277F5B", "4DA968", "83D074")
    _canopy("High crown", -0.9, 0.5, 12.7, 4.6, 4.2, 4.8, 17, "388759", "65B966", "98DA73")


def _fir_tier(name, cx, cy, z, radius, rise, yaw):
    # Dark boughs show below the snow. The cap laps lower over alternating
    # branch tips so the snowy edge varies continuously around the tree.
    angles = [math.radians(yaw) + i * math.tau / 8 for i in range(8)]
    tips = [1.0, 0.91, 1.02, 0.92, 1.06, 0.91, 0.99, 0.93]

    def ring(scale, above, drifts=(0,) * 8, dx=0):
        return [
            (
                cx + dx + scale * radius * tips[i] * math.cos(a),
                cy + scale * radius * tips[i] * 0.97 * math.sin(a),
                z + above + drifts[i] * rise,
            )
            for i, a in enumerate(angles)
        ]

    greens = ("327B6B", "3E8870", "4B967B", "38846E")
    rings = [
        ring(0.72, 0.05 * rise),
        ring(1.0, 0.01 * rise, (0.01, 0.07, 0.00, 0.05, 0.02, 0.08, 0.01, 0.04)),
        ring(0.93, 0.15 * rise, (0.00, -0.04, 0.08, 0.02, -0.05, 0.04, 0.07, 0.00)),
        ring(0.68, 0.48 * rise, dx=0.16),
        ring(0.12, 0.95 * rise, dx=0.36),
    ]
    _loft(
        name,
        rings,
        [
            greens,
            greens,
            ("C7DEE6", "D7EAEB", "BCD8E1", "E4F1EE"),
            ("EAF5F4", "DCEDEE", "D3E6EB", "F5FAF5"),
        ],
        bottom="276956",
        top="E9F5F2",
    )


def _fir():
    _path(
        "Fir trunk",
        [(0, 0, 0), (0.12, 0.1, 3.3), (0.12, 0.2, 10.8)],
        [1.12, 0.92, 0.48],
        ("7D5949", "8C6750", "725443", "98745A"),
        6,
    )
    _fir_tier("Lower snow mantle", 0, 0, 3.15, 6.6, 7.7, 11)
    _fir_tier("Middle snow mantle", 0.15, 0.12, 7.00, 5.3, 6.6, 29)
    _fir_tier("Terminal crown", 0.3, 0.22, 10.67, 3.95, 7.3, 7)


def _frond(name, crown, length, width, heading, bend, lift, colors):
    # Each blade is one solid pleated ribbon. Paired notches scallop the edges
    # and the raised keel remains visible when the crown is seen from below.
    cx, cy, cz = crown
    forward = Vector((math.cos(heading), math.sin(heading), 0))
    across = Vector((-forward.y, forward.x, 0))
    vertices = []
    rings = (
        (0, 0.05),
        (0.17, 0.57),
        (0.37, 1.0),
        (0.43, 0.67),
        (0.58, 0.98),
        (0.64, 0.63),
        (0.76, 0.74),
        (0.81, 0.47),
        (0.96, 0.24),
        (1, 0.025),
    )
    for t, w in rings:
        center = Vector((cx, cy, cz)) + forward * (length * t) + across * (bend * t * t)
        center.z += lift * math.sin(t * math.pi) - 0.23 * length * t * t
        l, r = center + across * (w * width), center - across * (w * width)
        keel = center.copy()
        keel.z += w * 0.47
        lower = center.copy()
        lower.z -= max(0.055, w * 0.15)
        vertices.extend((tuple(r), tuple(keel), tuple(l), tuple(lower)))
    # A ring seen along the frond goes right → high keel → left → bottom.
    faces, paints = [(0, 1, 2, 3)], [colors[2]]
    for j in range(len(rings) - 1):
        for k, paint in enumerate(colors):
            i, n = 4 * j + k, 4 * j + (k + 1) % 4
            faces.append((i, i + 4, n + 4, n))
            paints.append(paint)
    faces.append(tuple(reversed(range(len(vertices) - 4, len(vertices)))))
    paints.append(colors[1])
    return _mesh(name, vertices, faces, paints)


def _palm():
    # A leaning trunk with small, angled leaf scars ends in an asymmetric radial crown.
    levels = [(0, 0, 0), (-0.16, 0.12, 2.9), (0.12, 0.24, 6.1), (0.93, 0.45, 9.8), (2.2, 0.72, 13.6)]
    bark = ("91684C", "AA7C56", "80583F", "B48861", "93694C", "A47855")
    _path("Curved palm trunk", levels, [1.03, 0.85, 0.73, 0.61, 0.56], bark, 7, -0.18)
    for i, (cx, cy, z, r) in enumerate(
        (
            (-0.06, 0.04, 1.1, 0.99),
            (-0.08, 0.16, 4.1, 0.83),
            (0.4, 0.32, 7.4, 0.73),
            (1.34, 0.56, 11.05, 0.63),
        )
    ):
        _path(
            f"Old leaf joint {i + 1}",
            [(cx, cy, z), (cx + 0.04, cy + 0.02, z + 0.23)],
            [r * 1.04, r],
            ("B88A5D", "C39C6E", "AB8059"),
            7,
            -0.18,
        )
    crown = levels[-1]
    for i, (length, angle) in enumerate(
        ((8.1, 0), (8.8, 52), (7.2, 103), (8.4, 149), (8.8, 207), (7.7, 259), (8.1, 312))
    ):
        colors = (
            ("62BE72", "78CE73", "33895E", "408E5D"),
            ("4DAF72", "67C481", "297E5B", "348960"),
            ("78BF65", "91D575", "3F945C", "579D62"),
        )[i % 3]
        _frond(
            f"Pleated fan {i + 1}",
            crown,
            length,
            1.18 + (i % 3) * 0.11,
            math.radians(angle),
            (-1) ** i * 0.81,
            1.45 + (i % 3) * 0.41,
            colors,
        )
    for i, (dx, dy, h) in enumerate(((0.2, -0.58, 1.1), (-0.45, -0.27, 0.9), (0.6, 0.24, 1.02))):
        x, y, z = crown[0] + dx, crown[1] + dy, crown[2] - 1.1
        _loft(
            f"Seed pod {i + 1}",
            [
                _section(x, y, z, 0.24, 0.24),
                _section(x, y, z + h * 0.4, 0.49, 0.48),
                _section(x, y, z + h, 0.25, 0.26),
            ],
            [("9BA65A",), ("B6BA68",)],
        )


def _cloth(name, outer, thickness, paint, hem):
    # outer rows go back → front, each section runs left → right across the roof.
    ny, nx = len(outer), len(outer[0])
    coordinates = [tuple(point) for row in outer for point in row]
    count = len(coordinates)
    vertices = coordinates + [(x, y, z - thickness) for x, y, z in coordinates]
    faces, colors = [], []
    for j in range(ny - 1):
        for k in range(nx - 1):
            a = j * nx + k
            f = (a, a + nx, a + nx + 1, a + 1)
            faces.extend((f, tuple(count + i for i in reversed(f))))
            colors.extend((paint(j, k), hem))
    perimeter = list(range(nx - 1, -1, -1)) + [j * nx for j in range(1, ny)]
    perimeter += list(range((ny - 1) * nx + 1, ny * nx)) + [
        j * nx + nx - 1 for j in range(ny - 2, 0, -1)
    ]
    for i, p in enumerate(perimeter):
        q = perimeter[(i + 1) % len(perimeter)]
        faces.append((q, p, p + count, q + count))
        colors.append(hem)
    return _mesh(name, vertices, faces, colors)


def _tent(cold):
    base, shade, trim = ("517EA4", "3A668C", "AFD6E4") if cold else ("CE705D", "AF5147", "EFC185")
    seam, rope, wood = ("80ACC3" if cold else "E59C72"), "C9B98F", ("715A4A", "886949", "745442")
    # The fabric sags between two ridge poles. Narrow transverse bands are cut
    # into the same roof mesh, so its two colors meet along a shared edge.
    ys = (5.15, 4.78, 2.4, 0.0, -2.4, -4.78, -5.42)
    xs, hs = (
        (-4.94, -4.60, -2.17, -0.30, 0, 0.30, 2.17, 4.60, 4.94),
        (0.36, 0.74, 3.59, 5.74, 6.02, 5.74, 3.59, 0.74, 0.36),
    )
    roof = []
    for y in ys:
        sag = max(0, 1 - abs(y / 5.15))
        roof.append(
            [
                (
                    x * (1 - 0.045 * sag * (abs(x) / 4.94)),
                    y,
                    z - sag * (0.32 + 0.17 * abs(x) / 4.94) * min(1, z / 1.4),
                )
                for x, z in zip(xs, hs, strict=True)
            ]
        )

    def roof_color(j, k):
        if k in (0, 7) or j in (0, 5):
            return trim
        if k in (3, 4):
            return seam
        return shade if k > 4 else base

    _cloth("Tensioned canvas fly", roof, 0.075, roof_color, shade)
    # Rear weather panel and two tied-back front curtains keep the doorway readable.
    for name, points in (
        ("Rear curtain", [(-4.44, 4.8, 0.18), (0, 4.8, 5.82), (4.44, 4.8, 0.18)]),
        (
            "West tied flap",
            [(-4.52, -5.03, 0.25), (0, -5.07, 5.9), (-1.87, -5.14, 2.4), (-2.94, -5.05, 0.13)],
        ),
        (
            "East tied flap",
            [(4.52, -5.03, 0.25), (2.94, -5.05, 0.13), (1.87, -5.14, 2.4), (0, -5.07, 5.9)],
        ),
    ):
        # The back and front of each cloth panel have their own faces for runtime backface culling.
        n = len(points)
        pts = points + [(x, y + 0.06, z) for x, y, z in points]
        faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [
            (i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)
        ]
        _mesh(name, pts, faces, [base, shade] + [trim] * n)
    for end in (-1, 1):
        y = end * 4.92
        _path("Spruce ridge post", [(0, y, 0), (0, y, 6.38)], [0.2, 0.17], wood, 6)
        _path("Canvas ridge dowel", [(0, y, 6.01), (0, y + end * 0.56, 6.06)], [0.19, 0.16], wood, 6)
        for side in (-1, 1):
            x = side * 5.85
            _path(
                "Hammered stake",
                [(x, y + end * 0.97, 0), (x + side * 0.22, y + end * 1.18, 0.74)],
                [0.14, 0.17],
                wood,
                5,
            )
            _path(
                "Guy rope",
                [
                    (side * 3.53, y, 2.02),
                    (side * 4.55, y + end * 0.42, 1.19),
                    (x + side * 0.15, y + end * 1.10, 0.53),
                ],
                [0.08] * 3,
                (rope,),
                5,
            )
    _loft(
        "Woven bed mat",
        [_section(0, 0, 0.03, 2.9, 4.28), _section(0, 0, 0.16, 2.91, 4.28)],
        [("9B8266",)],
        top="CAB88E",
    )
    _path(
        "Rolled sleeping blanket",
        [(-2.15, 2.95, 0.58), (0.2, 2.95, 0.58)],
        [0.56, 0.56],
        ("7A8E86", "869C8D", "637D77"),
        8,
        0.16,
    )


ROCK = {
    "Moss": ("6D8182", "91A39B", "AFBA9F", "81A977", "A8C486"),
    "Sand": ("A56B51", "BD825D", "DFAC78", "EABD86", "F2CB96"),
    "Snow": ("607995", "829BB2", "A9BFCE", "C2DDE6", "E6F4F5"),
}


def _rock(name, x, y, z, rx, ry, h, angle, family, salt):
    dark, rock, ledge, cap, light = ROCK[family]
    # Fractures taper independently around the footprint, with an inset soft
    # stratum below the overhanging cap. The top slopes toward the display face.
    lift = (0.04, 0.00, 0.07, 0.20, 0.15, 0.28, 0.11, 0.06)

    def level(dz, sx, sy, dx, dy, tilt):
        return _section(
            x + dx * rx,
            y + dy * ry,
            z + dz * h,
            sx * rx,
            sy * ry,
            angle,
            lift=[lift[(i + salt) % 8] * tilt * h for i in range(8)],
        )

    rings = [
        level(0, 0.89, 0.88, 0, 0, 0),
        level(0.29, 1, 1, 0.02, 0, 0.35),
        level(0.60, 0.91, 0.93, -0.03, 0.01, 0.64),
        level(0.65, 0.89, 0.91, -0.03, 0.02, 0.64),
        level(0.73, 0.94, 0.93, -0.03, 0.02, 0.64),
        level(0.91, 0.74, 0.76, -0.07, 0.04, 0.34),
    ]
    _loft(
        name,
        rings,
        [
            (dark, rock, rock),
            (rock, rock, dark, rock, rock, ledge),
            (ledge,),
            (cap,),
            (cap, light, cap, cap),
        ],
        bottom=dark,
        top=light,
    )


def _fern(x, y, z, size):
    # Thick, folded leaves are visible from either side of a mountain module.
    for j, (turn, reach, rise) in enumerate(
        ((-40, 1.1, 0.69), (36, 0.83, 1.13), (111, 1.16, 0.97), (188, 1.05, 0.8), (259, 0.79, 1.24))
    ):
        angle = math.radians(turn)
        direction = Vector((math.cos(angle), math.sin(angle), 0))
        across = Vector((-direction.y, direction.x, 0))
        root = Vector((x, y, z))
        joint = root + size * (direction * reach * 0.34 + Vector((0, 0, rise * 0.65)))
        tip = root + size * (direction * reach + Vector((0, 0, rise)))
        verts = [
            root,
            joint - across * size * 0.18,
            joint + Vector((0, 0, size * 0.14)),
            joint + across * size * 0.18,
            joint - Vector((0, 0, size * 0.06)),
            tip,
        ]
        # Ring order below points opposite the base → tip direction.
        ring = (1, 2, 3, 4)
        faces = []
        colors = []
        for i, a in enumerate(ring):
            b = ring[(i + 1) % 4]
            faces.extend(((0, a, b), (5, b, a)))
            c = ("6EAC59", "96C36B", "478C55", "528F55")[i]
            colors.extend((c, c))
        _mesh(f"Hillside fern blade {j + 1}", verts, faces, colors)


def _hoodoo(x, y, z, radius, height):
    # Alternating hard and soft strata weather into a freestanding capped needle.
    profile = (
        (0, 0.99, 0),
        (0.18, 0.91, 0.04),
        (0.52, 0.60, 0.12),
        (0.71, 0.57, 0.20),
        (0.75, 0.94, 0.22),
        (0.91, 0.98, 0.25),
        (1, 0.72, 0.26),
    )
    sections = [
        _section(x + tilt * radius, y, z + h * height, r * radius, r * radius * 0.74, -13)
        for h, r, tilt in profile
    ]
    _loft(
        "Wind-carved hoodoo",
        sections,
        [("B67B58",), ("CE9767", "C08960"), ("DAA978",), ("A76D50",), ("EAB47D", "D89E6D"), ("F2C993",)],
        top="F1D3A0",
    )


def _blue_ice_plate(x, y, z, w, h, lean):
    outline = ((-1, -0.6), (-0.58, -1), (0.83, -0.86), (1, 0.35), (0.6, 0.95), (-0.87, 0.68))
    sections = [
        _section(x, y, z, w, w * 0.32, 8, outline=outline),
        _section(x + lean * w * 0.73, y + 0.15 * w, z + 0.72 * h, w * 0.8, w * 0.26, 8, outline=outline),
        _section(
            x + lean * w,
            y + 0.18 * w,
            z + 0.88 * h,
            w * 0.54,
            w * 0.16,
            8,
            outline=outline,
            lift=(0, h * 0.03, h * 0.12, h * 0.1, h * 0.02, 0),
        ),
    ]
    _loft(
        "Blue ice fracture",
        sections,
        [("82B8CE", "9CC9DA", "78AEC5"), ("BCDCE6", "A2CFDF", "D1E7EB")],
        top="DBEDF0",
    )


def _talus(family):
    _rock("Split ledge", -0.65, 0.26, 0, 3.35, 2.85, 4.15, -8, family, 1)
    _rock("Dropped block", 2.48, -0.63, 0, 1.62, 1.71, 2.02, 13, family, 6)
    _rock("Spall", -2.65, -1.92, 0, 1.28, 1.05, 1.13, -16, family, 3)
    if family == "Moss":
        _fern(1.76, -1.1, 1.59, 1.18)
    elif family == "Sand":
        _hoodoo(2.67, 1.18, 0, 1.02, 3.58)
    else:
        _blue_ice_plate(-1.25, -2.24, 0, 1.2, 3.1, -0.34)
        _blue_ice_plate(1.15, -1.64, 0, 0.98, 1.85, 0.24)


def _ridge(family):
    # The projecting face and high, retreating rim form a real two-step skyline.
    # Offsetting the ends of the three rock masses allows adjacent tiles to overlap.
    _rock("Layered main buttress", -2.4, 2.3, 0, 13.4, 4.8, 20.2, -3, family, 2)
    _rock("Offset return", 11.4, 1.9, 0, 5.25, 4.3, 14.9, 6, family, 5)
    _rock("Shelf at foot", -0.5, -3.4, 0, 12.7, 4.0, 7.7, -5, family, 3)
    _rock("Talus fan", -10.8, -4.9, 0, 4.1, 2.55, 3.7, 12, family, 6)
    if family == "Moss":
        _fern(7.2, -4.3, 7.02, 2.65)
        _fern(-9.9, -4.8, 6.78, 1.62)
    elif family == "Sand":
        _hoodoo(12.4, -2.1, 7.5, 2.9, 12.6)
        _hoodoo(-12.95, -2.85, 2.2, 1.8, 8.8)
    else:
        _blue_ice_plate(-6.8, -5.54, 4.8, 2.9, 7.2, -0.5)
        _blue_ice_plate(-3.15, -5.05, 5.1, 1.98, 5.12, 0.34)


def _quartz():
    _rock("Frosted matrix", 0, 0, 0, 2.65, 1.85, 1.02, 9, "Snow", 3)
    for i, (x, y, h, r, dx, dy, yaw) in enumerate(
        (
            (0.28, 0.25, 6.95, 1.02, 0.88, 0.44, 9),
            (-1.15, 0.32, 4.85, 0.74, -0.88, 0.16, 31),
            (0.78, -0.81, 3.65, 0.65, 0.98, -0.38, 7),
            (-0.62, -0.8, 2.75, 0.44, -0.2, -0.53, 24),
        )
    ):
        ang = math.radians(yaw)
        outline = [
            (math.cos(ang + k * math.tau / 6), math.sin(ang + k * math.tau / 6)) for k in range(6)
        ]

        tip_facets = [0.04 * h, 0, 0.03 * h, 0.08 * h, 0.06 * h, 0.02 * h]
        rings = [
            _section(x + dx * t, y + dy * t, 0.45 + t * h, radius, radius, outline=outline, lift=lift)
            for t, radius, lift in (
                (0, r * 0.7, None),
                (0.17, r, None),
                (0.72, r * 0.94, tip_facets),
                (1, r * 0.07, None),
            )
        ]
        _loft(
            f"Six-sided ice quartz {i + 1}",
            rings,
            [
                ("68AEC6", "83C2D8"),
                ("75C0D5", "A5DCE5", "82CADE", "6BB8D1", "AADDE9", "8BD2DE"),
                ("D7F2F3", "B2E3EC", "DEF7F5", "A0D7E4", "C5EBEF", "B4E3E8"),
            ],
            top="E6FBF9",
        )


def build_assets(kit):
    assets = (
        ("RibbonleafTree", _broadleaf),
        ("SnowFir", _fir),
        ("SandFanPalm", _palm),
        ("EmberSurveyTent", lambda: _tent(False)),
        ("GlacierSurveyTent", lambda: _tent(True)),
        ("GlacialQuartz", _quartz),
        ("MossTalus", lambda: _talus("Moss")),
        ("SunTalus", lambda: _talus("Sand")),
        ("SnowTalus", lambda: _talus("Snow")),
        ("GrassRidge", lambda: _ridge("Moss")),
        ("SandstoneRidge", lambda: _ridge("Sand")),
        ("RimeRidge", lambda: _ridge("Snow")),
    )
    for name, build in assets:
        kit.begin(name)
        build()
        kit.finish()
