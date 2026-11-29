"""Author the headquarters' sculpted collectibles and instruments in Blender.

build_assets(kit) expects begin(name) and finish() on the shared export kit. Source
coordinates are studs, with Z up and -Y forward. Each model's origin is at floor
height underneath its central mass. Materials carry the colors used in the atlas.
"""

import math

import bpy
from mathutils import Vector

PALETTE = {
    "Ink": "17283E",
    "Graphite": "35455C",
    "Silver": "9DB3C4",
    "Chalk": "FFF2CD",
    "Brass": "E6A446",
    "Gold": "FFCD66",
    "Lemon": "FFF2A1",
    "Copper": "C6774B",
    "DeepCopper": "9F503B",
    "Amber": "E99C59",
    "Umber": "684238",
    "Tan": "DCAD7C",
    "Biscuit": "F0C393",
    "Peach": "D38C78",
    "Iris": "552F4C",
    "Violet": "70659A",
    "Heather": "9489B7",
    "Lavender": "B8A7D5",
    "Midnight": "283852",
    "Marine": "3C5684",
    "Periwinkle": "7293BD",
    "Aqua": "72DAD1",
    "Ice": "C2FAE9",
    "Teal": "238F93",
    "Petrol": "235F6E",
    "Rubber": "344C57",
    "Apricot": "DD816A",
}


def material(name):
    key = "Hub_" + name
    previous = bpy.data.materials.get(key)
    if previous:
        return previous
    rgb = tuple(int(PALETTE[name][i : i + 2], 16) / 255 for i in (0, 2, 4))
    linear = tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb)
    m = bpy.data.materials.new(key)
    m.diffuse_color = (*linear, 1)
    m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = m.diffuse_color
    satin = name in {"Brass", "Gold", "Copper", "Silver", "Amber"}
    shader.inputs["Metallic"].default_value = 0.34 if satin else 0.035
    shader.inputs["Roughness"].default_value = 0.32 if satin else 0.57
    return m


def mesh(name, points, faces, colors, indices=(), smooth=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata(points, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    for color in colors:
        data.materials.append(material(color))
    for i, p in enumerate(data.polygons):
        p.use_smooth = smooth
        if indices:
            p.material_index = indices[i]
    return obj


def bevel(obj, radius):
    bevel_mod = obj.modifiers.new("Rounded hard edges", "BEVEL")
    bevel_mod.width = radius
    bevel_mod.segments = 2
    bevel_mod.limit_method = "ANGLE"
    bevel_mod.harden_normals = True
    normals = obj.modifiers.new("Face-weighted normals", "WEIGHTED_NORMAL")
    normals.keep_sharp = True
    return obj


def skin_rings(name, rings, colors, assign=None, smooth=True):
    n = len(rings[0])
    verts = [p for row in rings for p in row]
    faces = [tuple(reversed(range(n)))]
    mats = [0]
    for j in range(len(rings) - 1):
        for i in range(n):
            k = (i + 1) % n
            faces.append((j * n + i, j * n + k, (j + 1) * n + k, (j + 1) * n + i))
            mats.append(assign(j, i) if assign else 0)
    faces.append(tuple(range(len(verts) - n, len(verts))))
    mats.append(0)
    return mesh(name, verts, faces, colors, mats, smooth)


def section(value, power):
    return math.copysign(abs(value) ** power, value)


def animal_volume(name, sections, color, power=0.92, sides=14):
    """Transverse sculpting loops from nose to tail: y, z-center, width and height radii."""
    rings = []
    for y, z, rx, rz in sections:
        rings.append(
            [
                (rx * section(math.cos(a), power), y, z - rz * section(math.sin(a), power))
                for a in (2 * math.pi * i / sides for i in range(sides))
            ]
        )
    return skin_rings(name, rings, [color])


def oval(name, loc, radii, color, tilt=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=7, location=loc)
    obj = bpy.context.object
    obj.name = name
    # Bake the shape into the mesh so any downstream join preserves the sculpted ratios.
    for v in obj.data.vertices:
        v.co.x *= radii[0]
        v.co.y *= radii[1]
        v.co.z *= radii[2]
    obj.rotation_euler = tuple(math.radians(a) for a in tilt)
    obj.data.materials.append(material(color))
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj


def sweep(name, rows, colors, sides=8, facets=False, facet_colors=()):
    """Parallel-transport an elliptical section down a 3D centerline, including bends."""
    centers = [Vector(r[:3]) for r in rows]
    rings = []
    u = None
    for j, (c, r) in enumerate(zip(centers, rows)):
        tangent = (centers[min(j + 1, len(centers) - 1)] - centers[max(0, j - 1)]).normalized()
        if u is None:
            guide = Vector((0, 1, 0)) if abs(tangent.y) < 0.88 else Vector((1, 0, 0))
            u = tangent.cross(guide).normalized()
        else:
            u = (u - tangent * u.dot(tangent)).normalized()
        v = tangent.cross(u).normalized()
        rings.append(
            [
                tuple(c + u * (r[3] * math.cos(a)) + v * (r[4] * math.sin(a)))
                for a in (2 * math.pi * i / sides for i in range(sides))
            ]
        )
    return skin_rings(
        name,
        rings,
        colors,
        (lambda j, i: facet_colors[i % len(facet_colors)]) if facet_colors else None,
        smooth=not facets,
    )


def tube(name, points, radius, color, sides=7):
    return sweep(name, [(*p, radius, radius) for p in points], [color], sides)


def eyes(s, x, y, z, r, iris="Gold"):
    # Dark socket, colored iris, pupil and inset porcelain reflection. The pair reads on both three-quarter views.
    oval("Eye socket", (s * x, y, z), (r, 0.40 * r, 1.17 * r), "Ink", tilt=(0, -s * 8, 0))
    oval("Iris", (s * (x - 0.045 * r), y - 0.27 * r, z + 0.015 * r), (0.79 * r, 0.24 * r, 0.91 * r), iris)
    oval("Pupil", (s * (x - 0.07 * r), y - 0.43 * r, z + 0.01 * r), (0.46 * r, 0.16 * r, 0.63 * r), "Ink")
    oval("Catchlight", (s * (x - 0.23 * r), y - 0.59 * r, z + 0.34 * r), (0.25 * r, 0.12 * r, 0.26 * r), "Chalk")


def mirrored_rows(s, rows):
    return [(s * x, y, z, rx, rz) for x, y, z, rx, rz in rows]


def ram():
    animal_volume(
        "Boxy indigo fleece",
        [
            (-1.01, 1.30, 0.26, 0.35),
            (-0.76, 1.37, 0.74, 0.68),
            (-0.38, 1.33, 0.9, 0.78),
            (0.36, 1.27, 0.87, 0.75),
            (0.91, 1.21, 0.7, 0.63),
            (1.23, 1.23, 0.39, 0.43),
            (1.32, 1.25, 0.12, 0.17),
        ],
        "Violet",
        0.73,
        16,
    )
    # Scalloped guard fleece across the shoulders and haunches.
    for s in (-1, 1):
        for x, y, z, r in (
            (0.62, -0.48, 1.49, 0.33),
            (0.72, -0.13, 1.63, 0.31),
            (0.58, 0.35, 1.78, 0.26),
            (0.51, 0.82, 1.59, 0.27),
        ):
            oval("Fleece lock", (s * x, y, z), (r, 0.40, 0.35), "Heather", tilt=(12, s * 18, 0))
        for front, y in ((True, -0.59), (False, 0.73)):
            x = s * (0.68 if front else 0.58)
            sweep(
                "Tapered leg",
                [
                    (x, y, 1.19, 0.28, 0.25),
                    (x * 0.99, y + 0.04, 0.78, 0.24, 0.23),
                    (x, y - 0.07, 0.39, 0.16, 0.18),
                    (x, y - 0.12, 0.22, 0.20, 0.20),
                ],
                ["Violet"],
            )
            oval("Fetlock", (x, y - 0.07, 0.46), (0.24, 0.24, 0.17), "Chalk")
            for split in (-1, 1):
                oval("Split hoof", (x + split * 0.097, y - 0.14, 0.16), (0.117, 0.25, 0.16), "Midnight")
    oval("Upturned tail", (0, 1.27, 1.53), (0.29, 0.27, 0.41), "Heather", tilt=(-29, 0, 0))
    animal_volume(
        "Head and throat",
        [
            (-1.52, 1.87, 0.22, 0.29),
            (-1.33, 1.97, 0.48, 0.45),
            (-0.99, 2.02, 0.66, 0.55),
            (-0.64, 2.04, 0.67, 0.54),
            (-0.38, 2.02, 0.35, 0.34),
        ],
        "Heather",
        0.82,
    )
    animal_volume(
        "Cream wedge muzzle",
        [
            (-1.69, 1.72, 0.19, 0.15),
            (-1.61, 1.74, 0.32, 0.25),
            (-1.39, 1.77, 0.43, 0.29),
            (-1.16, 1.84, 0.46, 0.32),
            (-1.02, 1.86, 0.25, 0.23),
        ],
        "Biscuit",
        0.82,
    )
    oval("Velvet nose", (0, -1.655, 1.82), (0.22, 0.078, 0.115), "Iris")
    for s in (-1, 1):
        oval("Domino mask", (s * 0.421, -1.29, 2.065), (0.29, 0.16, 0.254), "Midnight", tilt=(0, s * 15, -s * 15))
        eyes(s, 0.431, -1.432, 2.065, 0.155, "Aqua")
        oval("Cream brow", (s * 0.39, -1.365, 2.30), (0.26, 0.115, 0.102), "Chalk", tilt=(0, -s * 15, 0))
        oval("Flared ear", (s * 0.73, -0.76, 2.17), (0.335, 0.15, 0.15), "Violet", tilt=(0, -s * 26, -s * 16))
        oval("Ear velvet", (s * 0.79, -0.862, 2.19), (0.18, 0.057, 0.078), "Peach", tilt=(0, -s * 23, 0))
        sweep(
            "Brass horn root",
            mirrored_rows(
                s,
                [
                    (0.50, -0.68, 2.27, 0.19, 0.21),
                    (0.68, -0.63, 2.38, 0.25, 0.24),
                    (0.80, -0.53, 2.44, 0.24, 0.24),
                    (0.88, -0.51, 2.54, 0.20, 0.21),
                ],
            ),
            ["Brass", "Gold"],
            8,
            True,
            (0, 0, 1, 1, 0, 0, 1, 0),
        )
        crown = [
            (0.77, -0.54, 2.44, 0.175, 0.185),
            (0.91, -0.55, 2.56, 0.19, 0.185),
            (0.98, -0.60, 2.71, 0.16, 0.16),
            (0.93, -0.69, 2.88, 0.13, 0.13),
            (0.79, -0.79, 3.04, 0.09, 0.09),
            (0.66, -0.86, 3.16, 0.014, 0.014),
        ]
        sweep("Inner prism", mirrored_rows(s, crown), ["Teal", "Aqua", "Ice", "Gold"], 6, True, (0, 1, 2, 2, 1, 3))
        sweep(
            "Fork prism",
            mirrored_rows(
                s,
                [
                    (0.96, -0.60, 2.71, 0.11, 0.115),
                    (1.08, -0.65, 2.83, 0.12, 0.10),
                    (1.14, -0.75, 2.98, 0.077, 0.07),
                    (1.22, -0.82, 3.085, 0.01, 0.01),
                ],
            ),
            ["Teal", "Aqua", "Ice"],
            6,
            True,
            (0, 1, 2, 2, 1, 0),
        )
    # Three simple tufts conceal the horn junction without obscuring the fork opening.
    for x, y, z, r in ((-0.24, -1.2, 2.41, 0.19), (0.07, -1.21, 2.48, 0.215), (0.31, -1.1, 2.43, 0.17)):
        oval("Forelock", (x, y, z), (r, 0.22, 0.20), "Chalk")


def scale_plate(row, sector):
    theta = math.radians(sector * 30)
    start = (-0.58, 0.005, 0.56)[row]

    def vertex(arc, dy, rise):
        a = theta + math.radians(arc)
        y = start + dy
        radius_x = 0.925 - 0.16 * y * y
        radius_z = 0.775 - 0.085 * y * y
        return ((radius_x + rise) * math.sin(a), y, 1.03 + (radius_z + rise) * math.cos(a))

    perimeter = ((-18, -0.29), (-10, -0.365), (11, -0.365), (18, -0.25), (17, 0.08), (1, 0.47), (-16, 0.095))
    bottom = [vertex(a, y, 0.033) for a, y in perimeter]
    edge = [vertex(a, y, 0.080) for a, y in perimeter]
    verts = bottom + edge + [vertex(0, -0.17, 0.152), vertex(0, 0.19, 0.133)]
    faces = [tuple(range(6, -1, -1))]
    ids = [0]
    for i in range(7):
        faces.append((i, (i + 1) % 7, 7 + (i + 1) % 7, 7 + i))
        ids.append(0)
    for tri, mat in (
        ((7, 8, 14), 1),
        ((8, 9, 14), 2),
        ((9, 10, 14), 1),
        ((10, 11, 15, 14), 1),
        ((11, 12, 15), 2),
        ((12, 13, 15), 1),
        ((13, 7, 14, 15), 1),
    ):
        faces.append(tri)
        ids.append(mat)
    return mesh(
        "Embossed copper scute", verts, faces, ["DeepCopper", ("Copper", "Amber", "Copper")[row], "Amber"], ids
    )


def pangolin():
    animal_volume(
        "Almond body",
        [
            (-1.14, 1.0, 0.32, 0.41),
            (-0.82, 1.03, 0.61, 0.55),
            (-0.37, 1.05, 0.88, 0.72),
            (0.23, 1.04, 0.89, 0.72),
            (0.74, 0.98, 0.75, 0.63),
            (1.13, 0.95, 0.41, 0.39),
        ],
        "Umber",
        0.91,
    )
    oval("Soft belly", (0, -0.025, 0.78), (0.76, 1.00, 0.49), "Biscuit")
    for row in range(3):
        for sector in range(-2, 3):
            scale_plate(row, sector)
    for s in (-1, 1):
        for j, y in enumerate((-0.72, 0.70)):
            x = s * (0.70 if j == 0 else 0.62)
            sweep(
                "Curved foreleg",
                [
                    (x * 0.80, y, 1.03, 0.29, 0.30),
                    (x, y - 0.015, 0.74, 0.294, 0.26),
                    (x * 1.14, y - 0.10, 0.41, 0.21, 0.22),
                    (x * 1.16, y - 0.19, 0.24, 0.19, 0.21),
                ],
                ["Tan"],
            )
            oval("Broad paddle paw", (x * 1.16, y - 0.21, 0.18), (0.28, 0.36, 0.18), "Tan")
            for k in (-1, 0, 1):
                px = x * 1.16 + k * 0.12
                sweep(
                    "Ivory foreclaw",
                    [
                        (px, y - 0.39, 0.22, 0.055, 0.057),
                        (px, y - 0.50, 0.17, 0.063, 0.064),
                        (px, y - 0.60, 0.10, 0.019, 0.018),
                    ],
                    ["Chalk"],
                    6,
                )
    animal_volume(
        "Wedge snout",
        [
            (-1.96, 1.02, 0.10, 0.11),
            (-1.82, 1.045, 0.22, 0.15),
            (-1.57, 1.14, 0.36, 0.25),
            (-1.35, 1.28, 0.52, 0.36),
            (-1.11, 1.34, 0.54, 0.40),
            (-0.87, 1.28, 0.45, 0.34),
        ],
        "Biscuit",
        0.92,
        14,
    )
    for s in (-1, 1):
        oval("Copper eye patch", (s * 0.36, -1.472, 1.35), (0.24, 0.125, 0.223), "Copper", tilt=(0, s * 15, -s * 16))
        eyes(s, 0.365, -1.562, 1.375, 0.139, "Gold")
        oval("Small ear", (s * 0.50, -1.02, 1.57), (0.15, 0.10, 0.16), "DeepCopper", tilt=(0, s * 17, 0))
        oval("Ear velvet", (s * 0.51, -1.102, 1.58), (0.080, 0.046, 0.09), "Peach")
    oval("Nose", (0, -1.94, 1.055), (0.13, 0.07, 0.085), "Ink")
    # The tail grows into a single open spiral. Its bright stripe follows the curve,
    # rather than cutting across the hole when the animal is seen from behind.
    spine = [(0, 0.86, 0.94, 0.28, 0.28), (0.24, 1.1, 0.91, 0.26, 0.23), (0.52, 1.3, 1.03, 0.23, 0.21)]
    rail = []
    for i in range(23):
        a = math.radians(-48 + 306 * i / 22)
        radius = 0.84 - 0.31 * i / 22
        x = radius * math.cos(a)
        y = 1.36 + 0.26 * i / 22
        z = 1.59 + radius * math.sin(a)
        r = 0.18 - 0.104 * i / 22
        spine.append((x, y, z, r, r))
        rail.append((x, y + r * 0.90, z, 0.041, 0.036))
    sweep("Open spring tail", spine, ["Copper", "Gold", "DeepCopper"], 9, True, (0, 0, 1, 1, 0, 2, 2, 0, 0))
    sweep("Warm tail pinstripe", rail, ["Lemon"], 6)
    end = spine[-1]
    oval("Spring tip", end[:3], (0.109, 0.10, 0.12), "Brass")


def bat_ear(s):
    # From a raised dark rim, the inner ear steps back into a warm-blue acoustic cup.
    outline = [
        (0.22, 1.84),
        (0.22, 2.06),
        (0.33, 2.32),
        (0.57, 2.54),
        (0.75, 2.58),
        (0.79, 2.36),
        (0.71, 2.07),
        (0.56, 1.85),
    ]
    cx, cz = 0.49, 2.18
    rings = []
    for depth, size in ((-0.015, 0.89), (-0.20, 1), (-0.245, 0.74), (-0.13, 0.45)):
        rings.append(
            [(s * (cx + (x - cx) * size), depth + 0.07 * (z - cz), cz + (z - cz) * size) for x, z in outline]
        )
    n = len(outline)
    points = [p for ring in rings for p in ring] + [(s * cx, -0.088, cz)]
    faces = [tuple(reversed(range(n)))]
    ids = [0]
    for j, mat in enumerate((0, 1, 2)):
        for i in range(n):
            faces.append((j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i))
            ids.append(mat)
    for i in range(n):
        faces.append((3 * n + i, 3 * n + (i + 1) % n, len(points) - 1))
        ids.append(3)
    if s > 0:
        faces = [tuple(reversed(f)) for f in faces]
    mesh("Cupped sonar ear", points, faces, ["Midnight", "Marine", "Ice", "Periwinkle"], ids)


def bat_wing(s):
    # Fan three membrane panels between bent finger bones. Scallop centers pull inward and up.
    def p(pt):
        return (s * pt[0], pt[1], pt[2])

    wrist = (0.86, -0.035, 1.49)
    tips = [(0.48, 0.29, 0.74), (0.89, 0.47, 0.58), (1.42, 0.43, 0.70), (2.09, 0.30, 1.33)]
    leading = (1.47, 0.055, 1.63)
    border = [(0.38, 0.06, 1.24), (0.48, 0.29, 0.74)]
    for j in range(3):
        a = Vector(tips[j])
        b = Vector(tips[j + 1])
        mid = a.lerp(b, 0.50)
        mid.z += (0.16, 0.22, 0.25)[j]
        mid.y -= 0.05
        border.extend((tuple(mid), tuple(b)))
    border.extend((leading, wrist))
    points = [p(v) for v in border]
    n = len(points)
    points += [(x, y + 0.085, z) for x, y, z in points]
    faces = []
    ids = []
    for i in range(n - 2):
        faces.append((n - 1, i, i + 1))
        ids.append(1 if i in (2, 4, 6) else 0)
        faces.append((2 * n - 1, n + i + 1, n + i))
        ids.append(2)
    for i in range(n):
        faces.append((i, n + i, n + (i + 1) % n, (i + 1) % n))
        ids.append(2)
    if s < 0:
        faces = [tuple(reversed(f)) for f in faces]
    mesh("Scalloped wing membrane", points, faces, ["Marine", "Periwinkle", "Midnight"], ids)
    sweep(
        "Wing leading spar",
        mirrored_rows(
            s,
            [
                (0.35, 0.04, 1.30, 0.095, 0.105),
                (0.57, -0.015, 1.44, 0.101, 0.095),
                (*wrist, 0.095, 0.088),
                (*leading, 0.075, 0.063),
                (*tips[-1], 0.016, 0.019),
            ],
        ),
        ["Midnight"],
        7,
    )
    for i, v in enumerate(tips[1:3]):
        mid = Vector(wrist).lerp(Vector(v), 0.55)
        mid.z += 0.08
        sweep(
            "Wing finger",
            mirrored_rows(s, [(*wrist, 0.054, 0.052), (*mid, 0.038, 0.036), (*v, 0.014, 0.018)]),
            ["Midnight"],
            6,
        )
    for r in (0.26, 0.37):
        arc = [p((0.56 + r * math.cos(a), 0.008 + r * 0.25, 1.28 - r * math.sin(a))) for a in (0.2, 0.58, 0.95, 1.3)]
        tube("Echo marking", arc, 0.021, "Aqua", 5)


def bat():
    animal_volume(
        "Pear-shaped torso",
        [
            (-0.48, 1.06, 0.25, 0.35),
            (-0.34, 0.99, 0.47, 0.60),
            (-0.06, 1.03, 0.53, 0.70),
            (0.20, 1.01, 0.49, 0.61),
            (0.39, 1.04, 0.30, 0.36),
        ],
        "Marine",
    )
    oval("Blue ruff", (0, -0.28, 1.24), (0.53, 0.29, 0.46), "Periwinkle")
    for x, z, r in ((-0.26, 1.18, 0.18), (0, 1.09, 0.22), (0.26, 1.18, 0.18)):
        oval("Chest feather", (x, -0.478, z), (r, 0.1, r * 1.24), "Ice", tilt=(0, x * 30, 0))
    animal_volume(
        "Broad masked head",
        [
            (-0.68, 1.63, 0.23, 0.27),
            (-0.54, 1.68, 0.52, 0.39),
            (-0.31, 1.71, 0.64, 0.44),
            (0.0, 1.70, 0.57, 0.43),
            (0.18, 1.66, 0.33, 0.32),
        ],
        "Marine",
        0.84,
    )
    for s in (-1, 1):
        bat_ear(s)
        bat_wing(s)
        oval("Mask", (s * 0.35, -0.534, 1.72), (0.26, 0.14, 0.23), "Midnight", tilt=(0, s * 20, 0))
        eyes(s, 0.343, -0.646, 1.713, 0.139, "Gold")
        oval("Brow tip", (s * 0.35, -0.62, 1.91), (0.157, 0.06, 0.063), "Periwinkle", tilt=(0, -s * 15, 0))
        oval("Winged foot", (s * 0.214, -0.02, 0.22), (0.14, 0.19, 0.22), "Midnight")
        for k in (-1, 1):
            tube(
                "Tiny claw",
                [
                    (s * 0.214 + k * 0.047, -0.10, 0.13),
                    (s * 0.214 + k * 0.065, -0.21, 0.07),
                    (s * 0.214 + k * 0.07, -0.24, 0.035),
                ],
                0.035,
                "Brass",
                5,
            )
    oval("Snout", (0, -0.625, 1.58), (0.20, 0.13, 0.13), "Periwinkle")
    oval("Button nose", (0, -0.74, 1.62), (0.097, 0.052, 0.063), "Ink")


def deck(name, w, d, z1, z2, cut, color, bev=0.04):
    w /= 2
    d /= 2
    poly = [
        (-w + cut, -d),
        (w - cut, -d),
        (w, -d + cut),
        (w, d - cut),
        (w - cut, d),
        (-w + cut, d),
        (-w, d - cut),
        (-w, -d + cut),
    ]
    rings = [[(x, y, z) for x, y in poly] for z in (z1, z2)]
    return bevel(skin_rings(name, rings, [color], smooth=False), bev)


def circular(name, anchor, axis, profile, colors, stripes=(), segments=36):
    """Revolve the profile (axial distance, radius) around an arbitrary shaft."""
    axis = Vector(axis).normalized()
    center = Vector(anchor)
    u = Vector((1, 0, 0))
    v = axis.cross(u).normalized()
    u = v.cross(axis).normalized()
    rings = [
        [
            tuple(center + axis * z + r * (u * math.cos(a) + v * math.sin(a)))
            for a in (i * 2 * math.pi / segments for i in range(segments))
        ]
        for z, r in profile
    ]
    return skin_rings(name, rings, colors, lambda j, i: stripes[j] if stripes else 0)


def bolt(name, x, y, z, r=0.15):
    circular(
        name, (x, y, z), (0, 0, 1), [(0, r * 0.8), (0.025, r), (0.095, r), (0.12, r * 0.75)], ["Brass"], segments=6
    )
    tube("Screw slot", [(x - r * 0.42, y, z + 0.122), (x + r * 0.42, y, z + 0.122)], 0.015, "Umber", 5)


def station():
    deck("Chamfered base", 6.6, 5.7, 0, 0.29, 0.63, "Midnight", 0.075)
    deck("Continuous brass piping", 6.49, 5.61, 0.26, 0.385, 0.60, "Brass", 0.045)
    deck("Midnight enamel footboard", 6.34, 5.45, 0.36, 0.55, 0.59, "Petrol", 0.055)
    deck("Recessed stance mat", 5.89, 4.96, 0.54, 0.595, 0.60, "Rubber", 0.022)
    for s in (-1, 1):
        for y in (-2.14, 2.14):
            bolt("Captive deck bolt", s * 2.66, y, 0.584)
        for j in range(5):
            y = -2.01 + j * 0.19
            tube("Anti-slip rib", [(s * 2.29, y, 0.624), (s * 1.50, y + 0.08, 0.624)], 0.043, "Silver", 6)
    stem = (0, 0.25, 0.60)
    circular(
        "Suspended base",
        stem,
        (0, 0, 1),
        [(0, 1.37), (0.1, 1.53), (0.22, 1.56), (0.31, 1.40), (0.46, 1.34)],
        ["Ink", "Silver"],
        (0, 0, 1, 0),
    )
    axis = Vector((0, -0.275, 1)).normalized()
    base = Vector((0, 0.30, 0.91))
    circular(
        "Oscillator housing",
        base,
        axis,
        [(0, 1.24), (0.12, 1.52), (0.24, 1.58), (0.65, 1.57), (0.72, 1.67), (0.81, 1.67), (0.91, 1.48)],
        ["Petrol", "Teal", "Brass"],
        (0, 0, 1, 0, 2, 2),
    )
    # The brass annulus has an open center where the optical lens rises.
    circular(
        "Dial bezel",
        base,
        axis,
        [(0.86, 1.55), (0.94, 1.62), (1.05, 1.58), (1.075, 1.31), (1.025, 1.25), (0.91, 1.25), (0.86, 1.55)],
        ["Gold", "Brass", "Ink"],
        (1, 1, 0, 1, 2, 2),
    )
    circular(
        "Faceted pressure lens",
        base,
        axis,
        [(0.96, 1.235), (1.07, 1.23), (1.20, 1.02), (1.29, 0.55), (1.31, 0.03)],
        ["Teal", "Aqua", "Ice"],
        (0, 0, 1, 2),
        segments=24,
    )
    u = Vector((1, 0, 0))
    v = axis.cross(u).normalized()
    face = base + axis * 1.087
    for i in range(20):
        theta = 2 * math.pi * i / 20
        direction = u * math.cos(theta) + v * math.sin(theta)
        tube(
            "Calibrated dial tick",
            [tuple(face + direction * 1.36), tuple(face + direction * (1.55 if i % 5 == 0 else 1.46))],
            0.019 if i % 5 else 0.032,
            "Ink",
            5,
        )
    for s in (-1, 1):
        support = [
            (s * 2.16, 0.96, 0.54, 0.33, 0.38),
            (s * 2.23, 0.93, 0.75, 0.39, 0.36),
            (s * 2.27, 0.81, 1.30, 0.32, 0.30),
            (s * 2.42, 0.48, 1.83, 0.26, 0.23),
            (s * 2.48, 0.33, 2.17, 0.25, 0.23),
        ]
        sweep("Forged handle tower", support, ["Petrol", "Teal", "Silver"], 8, True, (0, 0, 1, 1, 1, 0, 2, 0))
        oval("Pivot shield", (s * 2.48, 0.32, 2.11), (0.32, 0.37, 0.39), "Brass")
        circular(
            "Axle cap",
            (s * 2.48, 0.30, 2.13),
            (0, -1, 0),
            [(0, 0.28), (0.28, 0.32), (0.34, 0.25)],
            ["Gold", "Brass"],
            (1, 0),
            segments=12,
        )
        sweep(
            "Handle lever",
            [
                (s * 2.46, 0.38, 2.10, 0.14, 0.14),
                (s * 2.46, -0.10, 2.39, 0.15, 0.15),
                (s * 2.43, -0.45, 2.53, 0.16, 0.16),
            ],
            ["Silver"],
        )
        axis_grip = (0, -0.99, 0.10)
        circular(
            "Handle grip",
            (s * 2.43, -0.37, 2.51),
            axis_grip,
            [(0, 0.18), (0.07, 0.24), (0.2, 0.25), (0.73, 0.24), (0.84, 0.26), (0.91, 0.22)],
            ["Brass", "Umber", "Tan"],
            (0, 0, 1, 2, 0),
            segments=12,
        )
        for j in range(3):
            y = -0.64 - j * 0.14
            z = 2.54 + j * 0.014
            circular(
                "Wrapped grip",
                (s * 2.43, y, z),
                axis_grip,
                [(0, 0.247), (0.046, 0.255), (0.064, 0.246)],
                ["Tan"],
                segments=12,
            )


def badge():
    # A hard-enamel shield with elevated paw pads, a machined rim and a raised star.
    outline = [
        (-1.48, 2.5),
        (-1.56, 2.26),
        (-1.31, 1.25),
        (-0.79, 0.56),
        (0, 0.11),
        (0.79, 0.56),
        (1.31, 1.25),
        (1.56, 2.26),
        (1.48, 2.50),
        (0.65, 2.62),
        (0, 2.88),
        (-0.65, 2.62),
    ]

    def shield(name, scale, depth, color):
        loops = [[(x * scale, y, 1.5 + (z - 1.5) * scale) for x, z in outline] for y in (0.15, depth)]
        return bevel(skin_rings(name, loops, [color], smooth=False), 0.055)

    shield("Cast brass shield", 1, -0.10, "Brass")
    shield("Enamel field", 0.91, -0.147, "Petrol")
    oval("Central paw pad", (0, -0.21, 1.37), (0.51, 0.115, 0.40), "Gold")
    for x, z, r, rot in (
        (-0.62, 1.77, 0.19, 27),
        (-0.25, 2.045, 0.215, 11),
        (0.25, 2.045, 0.215, -11),
        (0.62, 1.77, 0.19, -27),
    ):
        oval("Raised toe", (x, -0.2, z), (r, 0.094, r * 1.2), "Chalk", tilt=(0, rot, 0))
    for s in (-1, 1):
        tube(
            "Edge engraving",
            [(s * 1.05, -0.207, 1.50), (s * 0.76, -0.207, 0.97), (s * 0.22, -0.207, 0.56)],
            0.035,
            "Aqua",
            6,
        )


def build_assets(kit):
    for name, sculpt in (
        ("PrismhornRam", ram),
        ("SpringbackPangolin", pangolin),
        ("EchowingBat", bat),
        ("ChargeStation", station),
        ("ShelterBadge", badge),
    ):
        kit.begin(name)
        sculpt()
        kit.finish()
