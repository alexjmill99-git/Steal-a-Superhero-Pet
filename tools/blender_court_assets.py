"""Blender originals for the four expedition gates and two post-clear rewards.

All coordinates are studs. The standing surface is Z=0 and the front is -Y.
The asset pipeline supplies begin(name) and finish() to capture each model.
"""

import math

import bmesh
import bpy
from mathutils import Vector

COLORS = {
    "Ink": "243749",
    "Navy": "34566C",
    "Enamel": "467789",
    "Midnight": "192F45",
    "Copper": "AF6D3D",
    "Brass": "DC9F51",
    "GoldEdge": "F6C679",
    "Cream": "FFEDC2",
    "Leather": "885037",
    "Grain": "945936",
    "Oak": "BB7544",
    "OakLight": "CD8C52",
    "Pewter": "8499A1",
    "Coast": "3486AF",
    "Turquoise": "53CCD2",
    "Chalk": "E8F1DD",
    "Glacier": "9DEAF1",
    "IceLight": "C6FAFF",
    "CurrentDeep": "175691",
    "CurrentBlue": "267DBB",
    "CurrentAqua": "329EC9",
    "CurrentGlint": "55D6E3",
    "Opal": "A2F4EE",
    "YardStone": "A0B4A9",
    "YardDeep": "688582",
    "YardTrim": "DCDDAD",
    "YardGlow": "D3FC98",
    "GroveStone": "83A596",
    "GroveDeep": "506D65",
    "GroveTrim": "C0CB9F",
    "GroveGlow": "A4F7B7",
    "BasinStone": "D9AC74",
    "BasinDeep": "AA774F",
    "BasinTrim": "F1D697",
    "BasinGlow": "FFEE86",
    "RimeStone": "A9C3D0",
    "RimeDeep": "66859A",
    "RimeTrim": "E5EEF1",
    "RimeGlow": "A7F5FF",
}
METALS = {"Pewter", "Brass", "Copper", "GoldEdge", "Navy", "Midnight", "Enamel"}
EMISSIVE = {"IceLight", "Opal", "YardGlow", "GroveGlow", "BasinGlow", "RimeGlow", "CurrentGlint"}


def material(key):
    name = "Expedition " + key
    existing = bpy.data.materials.get(name)
    if existing:
        return existing
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    srgb = [int(COLORS[key][i : i + 2], 16) / 255 for i in (0, 2, 4)]
    rgba = tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in srgb) + (1,)
    m.diffuse_color = rgba
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Metallic"].default_value = 0.43 if key in METALS else 0.06
    bsdf.inputs["Roughness"].default_value = 0.36 if key in METALS else 0.70
    if key in EMISSIVE:
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = 0.55
    return m


def solid(name, vertices, faces, colors, indices=None, bevel=0):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    if isinstance(colors, str):
        colors = (colors,)
    for key in colors:
        mesh.materials.append(material(key))
    if indices is not None:
        for polygon, index in zip(mesh.polygons, indices, strict=True):
            polygon.material_index = index
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def plaque(name, outline, front, back, color, bevel=0):
    """Extrude a die-cut plate in X-Z. Small bevels catch side light in Roblox."""
    n = len(outline)
    vertices = [(x, y, z) for y in (front, back) for x, z in outline]
    faces = [tuple(range(n)), tuple(range(n, 2 * n))]
    faces.extend((j, (j + 1) % n, (j + 1) % n + n, j + n) for j in range(n))
    return solid(name, vertices, faces, color, bevel=bevel)


def panel(name, x, y, z, w, d, h, color, cut=0, bevel=0):
    cut = min(cut, w * 0.48, h * 0.48)
    if cut:
        p = (
            (-w / 2 + cut, -h / 2),
            (w / 2 - cut, -h / 2),
            (w / 2, -h / 2 + cut),
            (w / 2, h / 2 - cut),
            (w / 2 - cut, h / 2),
            (-w / 2 + cut, h / 2),
            (-w / 2, h / 2 - cut),
            (-w / 2, -h / 2 + cut),
        )
    else:
        p = ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2))
    return plaque(name, [(x + px, z + pz) for px, pz in p], y - d / 2, y + d / 2, color, bevel)


def shell(name, x, y, levels, colors):
    """A cast or hewn body built from beveled horizontal octagonal courses."""
    vertices = []
    faces = []
    indices = []
    for z, w, d, c in levels:
        a, b = w / 2, d / 2
        c = min(a * 0.9, b * 0.9, c)
        for px, py in (
            (-a + c, -b),
            (a - c, -b),
            (a, -b + c),
            (a, b - c),
            (a - c, b),
            (-a + c, b),
            (-a, b - c),
            (-a, -b + c),
        ):
            vertices.append((x + px, y + py, z))
    for row in range(len(levels) - 1):
        for i in range(8):
            j = (i + 1) % 8
            faces.append((row * 8 + i, row * 8 + j, (row + 1) * 8 + j, (row + 1) * 8 + i))
            indices.append(min(row, len(colors) - 1))
    face_count = len(vertices)
    faces += [tuple(range(8)), tuple(range(face_count - 8, face_count))]
    indices += [0, len(colors) - 1]
    return solid(name, vertices, faces, colors, indices)


def rod(name, first, last, r, color, sides=10, top_radius=None):
    a, b = Vector(first), Vector(last)
    axis = (b - a).normalized()
    tangent = axis.cross(Vector((0, 1, 0)) if abs(axis.y) < 0.9 else Vector((0, 0, 1))).normalized()
    bitangent = axis.cross(tangent)
    vertices = []
    for c, radius in ((a, r), (b, r if top_radius is None else top_radius)):
        for j in range(sides):
            angle = 2 * math.pi * j / sides
            vertices.append(c + radius * (math.cos(angle) * tangent + math.sin(angle) * bitangent))
    faces = [tuple(range(sides)), tuple(range(sides, 2 * sides))]
    faces += [(j, (j + 1) % sides, (j + 1) % sides + sides, j + sides) for j in range(sides)]
    return solid(name, vertices, faces, color)


def ring_segment(name, x, z, angle_a, angle_b, inner, outer, front, back, color, segments=4, bevel=0):
    r1x, r1z = inner
    r2x, r2z = outer
    outer_points = []
    inner_points = []
    for i in range(segments + 1):
        a = angle_a + (angle_b - angle_a) * i / segments
        outer_points.append((x + r2x * math.cos(a), z + r2z * math.sin(a)))
        inner_points.append((x + r1x * math.cos(a), z + r1z * math.sin(a)))
    return plaque(name, outer_points + list(reversed(inner_points)), front, back, color, bevel)


def lens(name, x, y, z, rx, rz, depth, color, n=18):
    outline = [(x + rx * math.cos(j * math.tau / n), z + rz * math.sin(j * math.tau / n)) for j in range(n)]
    return plaque(name, outline, y - depth / 2, y + depth / 2, color)


def barrel_panel(name, x1, x2, z, angles, radii, color):
    """Curved, tapered staves running along the lid's longitudinal axis."""
    ry, rz = radii
    corners = []
    for radius in (1, 0.90):
        angles_to_visit = angles if radius == 1 else tuple(reversed(angles))
        for a in angles_to_visit:
            corners.append((math.sin(a) * ry * radius, z + math.cos(a) * rz * radius))
    n = len(corners)
    vertices = [(x, y, h) for x in (x1, x2) for y, h in corners]
    faces = [tuple(range(n)), tuple(range(n, 2 * n))] + [
        (i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)
    ]
    return solid(name, vertices, faces, color)


def dispatch_coffer():
    shell(
        "Iron sole",
        0,
        0,
        [(0, 6.65, 4.25, 0.42), (0.15, 7.12, 4.68, 0.48), (0.42, 7.18, 4.74, 0.48), (0.61, 6.98, 4.53, 0.44)],
        ("Midnight", "Navy", "Pewter"),
    )
    shell(
        "Carved oak case",
        0,
        0,
        [(0.52, 6.76, 4.35, 0.31), (0.68, 6.90, 4.43, 0.38), (2.89, 6.9, 4.43, 0.38), (3.10, 7.0, 4.50, 0.43)],
        ("Grain", "Oak", "OakLight"),
    )
    for side in (-1, 1):
        for j, h in enumerate((1.04, 1.67, 2.32)):
            panel(
                "Worn plank", 0, side * 2.237, h, 6.27, 0.12, 0.55, ("OakLight", "Oak", "OakLight")[j], 0.055, 0.02
            )
        for side_x in (-1, 1):
            x = side_x * 2.57
            panel("Leather binding", x, side * 2.34, 1.80, 0.80, 0.20, 2.43, "Leather", 0.10)
            panel("Hammered band", x, side * 2.47, 1.81, 0.55, 0.08, 2.38, "Brass", 0.14)
            for h in (0.88, 2.50):
                y = 2.55 * side
                rod("Band rivet", (x, y, h), (x, y + 0.1 * side, h), 0.115, "GoldEdge", 8, top_radius=0.085)
        # Slight breaks in the dark grain catch the light on close approach.
        for j, (x, h, width) in enumerate(((-1.42, 1.09, 0.94), (-1.20, 2.24, 0.61), (1.40, 1.69, 0.83))):
            plaque(
                "Split in oak",
                [(x - width / 2, h), (x - 0.16, h + 0.05), (x + width / 2, h + 0.025), (x + 0.11, h - 0.035)],
                side * 2.301,
                side * 2.325,
                "Grain",
            )
    shell(
        "Lid seal",
        0,
        0,
        [(2.76, 7.06, 4.66, 0.35), (2.84, 7.23, 4.79, 0.41), (3.11, 7.23, 4.79, 0.41), (3.22, 7.09, 4.62, 0.36)],
        ("Midnight", "Navy", "Pewter"),
    )
    spring = 3.16
    angles = [-math.pi / 2 + i * math.pi / 12 for i in range(13)]
    barrel_panel("Continuous lid liner", -3.46, 3.46, spring, angles, (2.22, 1.84), "Midnight")
    for i in range(8):
        a = -math.pi / 2 + i * math.pi / 8 + 0.009
        b = a + math.pi / 8 - 0.018
        barrel_panel(
            "Baked enamel stave",
            -3.41,
            3.41,
            spring,
            (a, (a + b) / 2, b),
            (2.29, 1.94),
            ("Navy", "Enamel", "Navy", "Enamel", "Navy", "Enamel", "Navy", "Enamel")[i],
        )
    for side in (-1, 1):
        x = side * 2.57
        barrel_panel("Over-lid leather", x - 0.42, x + 0.42, spring, angles, (2.39, 2.035), "Leather")
        barrel_panel("Folded brass strap", x - 0.28, x + 0.28, spring, angles, (2.43, 2.08), "Brass")
        end = 3.47 * side
        # Cast lids close the ends of the vault.
        section = [(-2.25, spring), (2.25, spring)] + [
            (2.25 * math.cos(j * math.pi / 12), spring + 1.91 * math.sin(j * math.pi / 12)) for j in range(1, 12)
        ]
        m = len(section)
        vertices = [(px, py, pz) for px in (end, end + side * 0.09) for py, pz in section]
        faces = [tuple(range(m)), tuple(range(m, 2 * m))] + [
            (i, (i + 1) % m, (i + 1) % m + m, i + m) for i in range(m)
        ]
        solid("End cap", vertices, faces, "Navy")
        for k, y in enumerate((-0.74, 0.74)):
            rod("Handle lug", (side * 3.34, y, 1.65), (side * 3.73, y, 1.65), 0.23, "Copper", 8)
            rod("Folded handle", (side * 3.74, y, 1.65), (side * 3.8, y, 1.22), 0.14, "Brass", 8)
        rod("Handle grip", (side * 3.8, -0.74, 1.22), (side * 3.8, 0.74, 1.22), 0.16, "Leather", 8)
        for sy in (-1, 1):
            shell(
                "Corner shoe",
                side * 3.08,
                sy * 1.96,
                [
                    (0.23, 0.79, 0.85, 0.11),
                    (0.32, 0.96, 0.99, 0.16),
                    (0.91, 0.84, 0.90, 0.14),
                    (1.0, 0.71, 0.77, 0.13),
                ],
                ("Midnight", "Copper", "Brass"),
            )
        rod("Back hinge", (side * 2.18, 2.23, 3.01), (side * 2.91, 2.23, 3.01), 0.22, "Brass", 12)
    panel("Latch gasket", 0, -2.495, 2.83, 2.03, 0.35, 1.95, "Midnight", 0.29, 0.045)
    panel("Stamped brass escutcheon", 0, -2.71, 2.90, 1.76, 0.20, 1.86, "GoldEdge", 0.32, 0.06)
    panel("Latch dark enamel", 0, -2.84, 2.92, 1.32, 0.15, 1.38, "Navy", 0.22, 0.045)
    # A paw in cream enamel identifies the dispatch service across all four courts.
    plaque(
        "Paw pad",
        [
            (-0.32, 2.65),
            (-0.32, 2.77),
            (-0.16, 2.96),
            (0, 3.02),
            (0.16, 2.96),
            (0.32, 2.77),
            (0.32, 2.65),
            (0.18, 2.60),
            (0, 2.65),
            (-0.18, 2.60),
        ],
        -2.986,
        -2.92,
        "Cream",
    )
    for x, h in ((-0.37, 3.03), (-0.13, 3.18), (0.13, 3.18), (0.37, 3.03)):
        lens("Enamel toe", x, -2.958, h, 0.095, 0.14, 0.08, "Cream", 8)


def vortex_face(x, z, y, side):
    """Staggering the faceted rings draws the current inward on both sides."""
    n = 24
    rings = ((0.12, -0.16), (0.64, -0.11), (1.36, -0.05), (2.08, 0.02), (2.68, 0.10))
    vertices = [(x, y - 0.17 * side, z)]
    for row, (r, relief) in enumerate(rings):
        for j in range(n):
            a = j * math.tau / n + row * 0.34
            vertices.append((x + r * math.cos(a), y + relief * side, z + r * math.sin(a)))
    faces = []
    indices = []
    palette = ("Opal", "CurrentGlint", "CurrentAqua", "CurrentBlue", "CurrentDeep")
    for j in range(n):
        faces.append((0, 1 + j, 1 + (j + 1) % n))
        indices.append(0)
    for k in range(len(rings) - 1):
        for j in range(n):
            a = 1 + k * n + j
            b = 1 + k * n + (j + 1) % n
            c = b + n
            d = a + n
            faces.append((a, b, c, d))
            indices.append((1, 2, 3, 3, 4, 4, 3, 2)[j % 8])
    # An open disk has no intrinsic outward normal. Orient it explicitly after
    # recalc so the default single-sided MeshPart renders both approaches.
    surface = solid("Spiralling aperture", vertices, faces, palette, indices)
    projected_area = sum(p.normal.y * p.area for p in surface.data.polygons)
    if projected_area * side < 0:
        surface.data.flip_normals()
        surface.data.update()


def transit_gate():
    shell(
        "Flared pedestal",
        0,
        0,
        [(0, 6.9, 3.55, 0.57), (0.12, 7.55, 4.0, 0.70), (0.46, 7.55, 4.0, 0.7), (0.74, 6.64, 3.42, 0.64)],
        ("Midnight", "Navy", "Pewter"),
    )
    shell(
        "Cream step",
        0,
        0,
        [(0.68, 6.56, 3.30, 0.62), (0.84, 6.86, 3.45, 0.65), (1.03, 6.48, 3.13, 0.62)],
        ("Brass", "Chalk"),
    )
    panel("Gimbal cradle", 0, 0, 1.38, 3.74, 2.55, 1.37, "Navy", 0.49, 0.12)
    cy = 4.85
    full = math.tau
    for j in range(2):
        ring_segment(
            "Continuous navy housing",
            0,
            cy,
            j * math.pi,
            (j + 1) * math.pi,
            (2.56, 2.56),
            (3.75, 3.75),
            -0.59,
            0.67,
            "Navy",
            12,
        )
    for j in range(10):
        a = (j + 0.025) * full / 10
        b = (j + 0.975) * full / 10
        ring_segment(
            "Glazed steel shoe",
            0,
            cy,
            a,
            b,
            (2.79, 2.79),
            (3.75, 3.75),
            -0.85,
            0.83,
            ("Chalk", "Turquoise", "Cream", "Coast", "Chalk")[j % 5],
            3,
            0.045,
        )
        # Thin interrupted brass rails enclose the visible current.
        for side in (-1, 1):
            y = side * 0.92
            ring_segment(
                "Gilt rim",
                0,
                cy,
                a,
                b,
                (2.69, 2.69),
                (2.83, 2.83),
                y - 0.055,
                y + 0.055,
                "GoldEdge" if j % 3 == 0 else "Pewter",
                3,
            )
        if j % 2 == 0:
            a = (a + b) / 2
            x = 3.31 * math.cos(a)
            h = cy + 3.31 * math.sin(a)
            lens("Rim insert", x, -0.925, h, 0.10, 0.10, 0.09, "Navy", 8)
    for side in (-1, 1):
        vortex_face(0, cy, side * 0.70, side)
        x = side * 3.49
        panel("Axle cheek", x, 0, cy, 0.68, 1.94, 1.29, "Midnight", 0.20, 0.06)
        lens("Axle bolt", x, -1.03, cy, 0.235, 0.235, 0.16, "GoldEdge", 8)
    # The rooftop is a silhouette cue when the player circles the device.
    panel("Beacon window", 0, 0.04, 8.61, 1.83, 1.20, 1.48, "Cream", 0.21, 0.065)
    panel("Beacon pane", 0, -0.609, 8.59, 0.81, 0.11, 0.70, "CurrentAqua", 0.14, 0.045)
    plaque(
        "Beacon pitched roof",
        [(-1.54, 8.93), (0, 10.11), (1.54, 8.93), (1.42, 8.65), (0, 9.49), (-1.42, 8.65)],
        -0.85,
        0.87,
        "Copper",
        0.055,
    )
    plaque(
        "Bright roof edge",
        [(-1.48, 8.93), (0, 10.02), (1.48, 8.93), (1.43, 8.83), (0, 9.86), (-1.43, 8.83)],
        -0.93,
        -0.85,
        "GoldEdge",
    )


GATE_KITS = (
    ("YardGaugeGate", "Yard", 29),
    ("GroveSeedGate", "Grove", 32),
    ("BasinSunGate", "Basin", 34),
    ("RimeSignalGate", "Rime", 36),
)


def gate_crest(kind, h, trim, glow):
    y = -3.10
    center = h + 3.40
    if kind in ("Yard", "Basin"):
        radius = 3.2 if kind == "Yard" else 3.85
        lens("Instrument bezel", 0, y, center, radius, radius, 1.52, "Brass", 24)
        lens(
            "Calibrated dial",
            0,
            y - 0.83,
            center,
            radius * 0.82,
            radius * 0.82,
            0.26,
            "Enamel" if kind == "Yard" else "Copper",
            24,
        )
        if kind == "Yard":
            for j in range(13):
                a = math.radians(-22 + j * 18.5)
                p = (math.cos(a) * 2.02, y - 1.08, center + math.sin(a) * 2.02)
                q = (math.cos(a) * 2.44, y - 1.08, center + math.sin(a) * 2.44)
                rod("Gauge ticks", p, q, 0.10 if j % 3 else 0.16, "Cream", 4)
            plaque(
                "Needle",
                [(-0.85, center - 0.53), (-0.31, center - 0.69), (1.80, center + 1.36), (0.18, center + 0.23)],
                y - 1.30,
                y - 1.15,
                glow,
            )
            lens("Hub stud", 0, y - 1.36, center, 0.30, 0.30, 0.20, "GoldEdge", 12)
        else:
            lens("Solar glass", 0, y - 1.04, center, 2.41, 2.41, 0.29, glow, 18)
            for j in range(11):
                a = math.radians(8 + j * 16.4)
                x, z = math.cos(a), math.sin(a)
                l = 6.46 if j % 2 == 0 else 5.35
                pts = [
                    (x * 3.42 - z * 0.32, center + z * 3.42 + x * 0.32),
                    (x * l, center + z * l),
                    (x * 3.42 + z * 0.32, center + z * 3.42 - x * 0.32),
                ]
                plaque("Sun ray", pts, y - 0.23, y + 0.69, "GoldEdge" if j % 2 else "Brass", 0.065)
    elif kind == "Grove":
        for s in (-1, 1):
            plaque(
                "Branch trident",
                [
                    (s * x, center + z)
                    for x, z in (
                        (0.4, -2.7),
                        (6.7, 2.0),
                        (8.6, 4.75),
                        (5.23, 3.67),
                        (5.60, 6.6),
                        (4.34, 5.53),
                        (3.12, 2.88),
                        (0.15, 0.66),
                    )
                ],
                y - 0.62,
                y + 0.91,
                "Copper",
                0.12,
            )
            plaque(
                "Enamel leaf",
                [
                    (s * x, center + z)
                    for x, z in ((2.12, 0.92), (4.35, 3.15), (6.66, 3.47), (5.73, 1.65), (3.31, 0.44))
                ],
                y - 0.80,
                y - 0.60,
                trim,
                0.08,
            )
            plaque(
                "Leaf vein",
                [(s * x, center + z) for x, z in ((2.83, 0.86), (5.99, 2.93), (3.55, 1.03))],
                y - 0.86,
                y - 0.79,
                "GoldEdge",
            )
        plaque(
            "Seed bezel",
            [
                (0, center + 4.25),
                (2.4, center + 0.85),
                (1.13, center - 1.38),
                (0, center - 2.26),
                (-1.13, center - 1.38),
                (-2.4, center + 0.85),
            ],
            y - 0.90,
            y + 0.68,
            "Brass",
            0.13,
        )
        plaque(
            "Seed lamp",
            [(0, center + 3.25), (1.59, center + 0.70), (0, center - 1.39), (-1.59, center + 0.70)],
            y - 1.10,
            y - 0.89,
            glow,
            0.07,
        )
    else:
        for s in (-1, 1):
            outline = [
                (s * x, center + z)
                for x, z in ((0.45, -2.39), (4.35, 1.39), (0, 7.65), (0, 5.63), (2.74, 1.57), (0.45, -0.79))
            ]
            plaque("Open polar crown", outline, y - 0.78, y + 0.88, trim, 0.10)
            plaque(
                "Side aerial",
                [
                    (s * x, center + z)
                    for x, z in (
                        (2.2, -0.6),
                        (7.52, 2.39),
                        (6.59, 3.11),
                        (5.84, 2.33),
                        (5.76, 4.40),
                        (4.82, 4.05),
                        (4.40, 1.68),
                        (2.15, 0.69),
                    )
                ],
                y - 0.40,
                y + 0.79,
                "Pewter",
                0.08,
            )
        plaque(
            "Polar beacon",
            [(0, center + 3.70), (1.03, center + 1.74), (0, center + 0.11), (-1.03, center + 1.74)],
            y - 0.95,
            y + 0.33,
            glow,
            0.06,
        )


def forward_gate_mesh(kind, h):
    stone, shade, trim, glow = (kind + k for k in ("Stone", "Deep", "Trim", "Glow"))
    spring = h - 9.1
    xmid = 12.75
    for s in (-1, 1):
        x = s * xmid
        # Broad shoulders and setbacks give the opening a clean 20-stud waist.
        shell(
            "Dressed pier boot",
            x,
            0,
            [
                (0, 5.50, 8.55, 0.7),
                (0.46, 5.5, 8.55, 0.7),
                (0.92, 5.18, 7.99, 0.6),
                (2.20, 5.18, 7.99, 0.6),
                (2.53, 4.72, 7.31, 0.5),
            ],
            (shade, trim, shade, trim),
        )
        shell(
            "Cut stone pier",
            x,
            0,
            [
                (2.36, 4.62, 6.86, 0.46),
                (3.76, 4.95, 7.05, 0.54),
                (spring - 2.14, 4.61, 6.46, 0.5),
                (spring, 5.23, 7.01, 0.58),
            ],
            (stone, stone, trim),
        )
        for z in (3.13, spring - 1.94):
            shell(
                "Bronze necking",
                x,
                0,
                [
                    (z, 4.96, 7.28, 0.5),
                    (z + 0.15, 5.18, 7.47, 0.55),
                    (z + 0.50, 5.18, 7.47, 0.55),
                    (z + 0.66, 4.98, 7.29, 0.5),
                ],
                ("Copper", "Brass", "GoldEdge"),
            )
        pts = [
            (s * p, z)
            for p, z in (
                (14.48, 0.1),
                (18.65, 0.1),
                (18.65, 2.95),
                (17.08, 6.31),
                (16.48, spring - 1.1),
                (14.92, spring + 3.0),
                (14.5, spring - 1.8),
            )
        ]
        plaque("Battered buttress", pts, -2.14, 2.41, shade, 0.16)
        pts = [(s * p, z) for p, z in ((16.22, 2.55), (17.24, 2.55), (16.0, spring - 1.5), (15.2, spring + 0.6))]
        plaque("Gilt buttress spine", pts, -2.35, -2.14, "Brass", 0.05)
        for sy in (-1, 1):
            y = sy * 3.59
            panel("Carved recess", x, y, spring * 0.51 + 1.8, 2.9, 0.39, spring - 6.7, shade, 0.57, 0.07)
            for k in range(3):
                z = 6.31 + k * (spring - 9.2) / 3
                pts = [
                    (x + s * dx, z + dz) for dx, dz in ((-0.78, -0.74), (0.49, -0.28), (0.80, 1.10), (-0.50, 0.64))
                ]
                plaque("Enamel route lozenge", pts, y + 0.24 * sy, y + 0.38 * sy, glow, 0.045)
        # Small pierced collars catch a grazing light from either field.
        for z in (5.18, spring - 3.60):
            for off in (-1.7, 1.7):
                lens("Pier face rivet", x + off, -3.40, z, 0.14, 0.14, 0.15, "Brass", 8)
    for j in range(11):
        a = j * math.pi / 11 + 0.009
        b = (j + 1) * math.pi / 11 - 0.009
        capstone = j == 5
        ring_segment(
            "Keystone" if capstone else "Cut voussoir",
            0,
            spring,
            a,
            b,
            (10.53, 9.1),
            (15.26, 13.30 + (1.05 if capstone else 0)),
            -3.79 if capstone else -3.42,
            3.62,
            trim if j in (2, 5, 8) else stone,
            2,
            0.12,
        )
        for side in (-1, 1):
            face = side * 3.59
            ring_segment(
                "Inner archivolt",
                0,
                spring,
                a + 0.005,
                b - 0.005,
                (10.64, 9.36),
                (11.16, 9.93),
                face - 0.10,
                face + 0.10,
                "Brass",
                2,
            )
        if j in (1, 3, 7, 9):
            ring_segment(
                "Luminous register",
                0,
                spring,
                a + 0.055,
                b - 0.055,
                (12.82, 11.22),
                (13.48, 11.80),
                -3.70,
                -3.43,
                glow,
                2,
            )
    # Two hangers and a solid mounting pad carry the retained native destination lettering.
    for x in (-4.9, 4.9):
        rod("Hanging sign link", (x, -2.93, h - 3.5), (x, -2.93, h + 0.5), 0.19, "Brass", 8)
    panel("Nameplate frame", 0, -3.03, h - 3.60, 13.24, 0.53, 2.61, "Brass", 0.33, 0.07)
    gate_crest(kind, h, trim, glow)


def build_assets(kit):
    kit.begin("DispatchCoffer")
    dispatch_coffer()
    kit.finish()
    kit.begin("TransitGate")
    transit_gate()
    kit.finish()
    for name, kind, height in GATE_KITS:
        kit.begin(name)
        forward_gate_mesh(kind, height)
        kit.finish()
