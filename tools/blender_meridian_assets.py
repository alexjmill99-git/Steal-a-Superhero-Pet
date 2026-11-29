"""Meridian Reach (World 1 zone 9) painted family, exported as MeridianPaint.

A twilight observatory plateau above the clouds: indigo-violet mesas with pale
lavender caps, luminous amethyst crystal, brass armillaries, telescope domes,
floating shard rocks, the brass orrery landmark and the observatory gate.

Coordinates are studs with Z up and the display front toward -Y. Each asset has
its ground pivot at the origin. The geometry helpers here are shared with
blender_seal_assets.py (SealPaint).

Painting notes for export_world_art.py: an asset whose name ends in "Ridge" is
painted entirely with the moulded brick-face stud grain, one 6 x 5 stud chart per
Blender object, so studded walls are built from separate face cells sized
6 x 5 studs. Elsewhere the object name picks the grain: "brass"/"gold" read as
metal, "stone" as strata, "banner" cloth as weave and everything else as enamel.
"""

import math

import bpy
from mathutils import Euler, Vector

from blender_field_assets import OUTLINE, _loft, _paint, _section

# ── Shared geometry helpers ─────────────────────────────────────────────────


def mesh(name, vertices, faces, colors, loc=(0, 0, 0), rot=(0, 0, 0)):
    """One flat-shaded object. `rot` is XYZ Euler degrees about the object origin."""
    data = bpy.data.meshes.new(name)
    data.from_pydata([tuple(v) for v in vertices], [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    slots = {}
    for polygon, color in zip(data.polygons, colors, strict=True):
        if color not in slots:
            slots[color] = len(data.materials)
            data.materials.append(_paint(color))
        polygon.material_index = slots[color]
        polygon.use_smooth = False
    obj.location = loc
    obj.rotation_euler = Euler(tuple(math.radians(a) for a in rot), "XYZ")
    return obj


def place(obj, loc=(0, 0, 0), rot=(0, 0, 0)):
    obj.location = loc
    obj.rotation_euler = Euler(tuple(math.radians(a) for a in rot), "XYZ")
    return obj


def studded_quad(name, origin, u, v, color, pitch=1.0):
    """Split a planar face into brick-face charts of 6 x 5 studs at `pitch`.

    u must run along the lower-numbered world axis of the face's plane (X before
    Y before Z) and u x v must point out of the solid.
    """
    o, u, v = Vector(origin), Vector(u), Vector(v)
    nu = max(1, round(u.length / (6 * pitch)))
    nv = max(1, round(v.length / (5 * pitch)))
    du, dv = u / nu, v / nv
    for i in range(nu):
        for j in range(nv):
            a = o + du * i + dv * j
            paint = color(i, j) if callable(color) else color
            mesh(name, [a, a + du, a + du + dv, a + dv], [(0, 1, 2, 3)], [paint])


def studded_box(name, x0, x1, y0, y1, z0, z1, color, top=None, faces="FBLRT", pitch=1.0, top_pitch=None):
    """An open-bottomed box whose visible faces carry square moulded studs."""
    h = z1 - z0
    if "F" in faces:
        studded_quad(name, (x0, y0, z0), (x1 - x0, 0, 0), (0, 0, h), color, pitch)
    if "B" in faces:
        studded_quad(name, (x1, y1, z0), (x0 - x1, 0, 0), (0, 0, h), color, pitch)
    if "R" in faces:
        studded_quad(name, (x1, y0, z0), (0, y1 - y0, 0), (0, 0, h), color, pitch)
    if "L" in faces:
        studded_quad(name, (x0, y1, z0), (0, y0 - y1, 0), (0, 0, h), color, pitch)
    if "T" in faces:
        studded_quad(name, (x0, y0, z1), (x1 - x0, 0, 0), (0, y1 - y0, 0), top or color, top_pitch or pitch)
    if "D" in faces:
        studded_quad(name, (x0, y1, z0), (x1 - x0, 0, 0), (0, y0 - y1, 0), color, top_pitch or pitch)


def capped_mass(name, x0, x1, y0, y1, courses, cap, cap_top, thickness=1.6, overhang=0.35, faces="FBLR", z0=0):
    """Stacked studded courses of (height, colour) under an overhanging studded cap slab."""
    z = z0
    for height, color in courses:
        studded_box(name, x0, x1, y0, y1, z, z + height, color, faces=faces)
        z += height
    o = overhang
    studded_box(
        name + " cap",
        x0 - o,
        x1 + o,
        y0 - o,
        y1 + o,
        z,
        z + thickness,
        cap,
        top=cap_top,
        faces=faces + "T",
        pitch=thickness / 5,
        top_pitch=1.0,
    )
    return z + thickness


def box(name, x, y, z, w, d, h, color, top=None, bottom=None, rot=None, front=None):
    """A plain rectangular solid centred on (x, y) with its base at z."""
    a, b = w / 2, d / 2
    vertices = [(-a, -b, 0), (a, -b, 0), (a, b, 0), (-a, b, 0), (-a, -b, h), (a, -b, h), (a, b, h), (-a, b, h)]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    colors = [bottom or color, top or color, front or color, color, color, color]
    return mesh(name, vertices, faces, colors, (x, y, z), rot or (0, 0, 0))


def slab(name, outline, y0, y1, color, side=None):
    """Extrude a polygon drawn counter-clockwise in (x, z) from y0 (front) to y1.

    The faces fan from the first point, so the outline must be star-shaped
    about it.
    """
    n = len(outline)
    vertices = [(x, y0, z) for x, z in outline] + [(x, y1, z) for x, z in outline]
    faces, paints = [], []
    for i in range(1, n - 1):
        faces.append((0, i, i + 1))
        faces.append((n, n + i + 1, n + i))
        paints.extend((color, color))
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, n + i, n + j, j))
        paints.append(side or color)
    return mesh(name, vertices, faces, paints)


def arc_points(cx, cz, radius, a0, a1, steps):
    return [
        (cx + radius * math.cos(math.radians(a0 + (a1 - a0) * k / steps)),
         cz + radius * math.sin(math.radians(a0 + (a1 - a0) * k / steps)))
        for k in range(steps + 1)
    ]


def spandrel(name, side, half_span, spring, radius, top, y0, y1, color, steps=8):
    """The solid between a semicircular arch's extrados and a flat course above it."""
    meet = math.degrees(math.asin(min(1.0, (top - spring) / radius)))
    corner = (half_span, top)
    arc = arc_points(0, spring, radius, meet, 0, steps)
    outline = [corner, arc[0]] + arc[1:] + [(half_span, spring)]
    if side < 0:
        outline = [corner] + list(reversed(outline[1:]))
        outline = [(-x, z) for x, z in outline]
    return slab(name, outline, y0, y1, color)


def ngon(radius, z, sides, turn=0.0, cx=0.0, cy=0.0, ry=None):
    ry = radius if ry is None else ry
    return [
        (cx + radius * math.cos(turn + k * math.tau / sides), cy + ry * math.sin(turn + k * math.tau / sides), z)
        for k in range(sides)
    ]


def column(name, x, y, z, r0, r1, h, sides, colors, top=None, bottom=None, turn=None, rot=None):
    """A tapered n-sided prism. `colors` cycles around the sides."""
    turn = math.pi / sides if turn is None else turn
    obj = _loft(name, [ngon(r0, 0, sides, turn), ngon(r1, h, sides, turn)], [tuple(colors)], bottom=bottom, top=top)
    return place(obj, (x, y, z), rot or (0, 0, 0))


def crystal(name, base, radius, height, tip, tilt=(0, 0), yaw=0, palette=None, tip_palette=None, sides=6):
    """A faceted crystal prism with a pointed termination, tilted about its base."""
    palette = palette or ("B9A6FF", "9A84F0", "7259D0", "9A84F0", "D4C8FF", "8A72E6")
    tip_palette = tip_palette or ("DDD3FF", "B9A6FF", "9A84F0", "C8BBFF", "EEE8FF", "B0A0FA")
    rings = [
        ngon(radius * 0.8, -0.5, sides, 0.3),
        ngon(radius, height * 0.18, sides, 0.3),
        ngon(radius * 0.94, height, sides, 0.3),
        ngon(radius * 0.08, height + tip, sides, 0.3),
    ]
    obj = _loft(name, rings, [palette, palette, tip_palette], bottom=palette[2], top=tip_palette[4])
    return place(obj, base, (tilt[0], tilt[1], yaw))


def band_ring(name, radius, width, thickness, segments, colors, loc=(0, 0, 0), rot=(0, 0, 0), arc=None):
    """A ring of rectangular section in the local XY plane.

    colors = (underside, outer face, upper face, inner face); a callable receives
    the segment index and returns that tuple. `arc` = (start, end) degrees leaves
    a capped open arc.
    """
    full = arc is None
    a0, a1 = (0.0, math.tau) if full else (math.radians(arc[0]), math.radians(arc[1]))
    count = segments if full else segments + 1
    section = (
        (radius - width / 2, -thickness / 2),
        (radius + width / 2, -thickness / 2),
        (radius + width / 2, thickness / 2),
        (radius - width / 2, thickness / 2),
    )
    vertices, faces, paints = [], [], []
    for k in range(count):
        a = a0 + (a1 - a0) * k / segments
        c, s = math.cos(a), math.sin(a)
        vertices.extend((r * c, r * s, z) for r, z in section)
    for k in range(segments):
        k2 = (k + 1) % count if full else k + 1
        tones = colors(k) if callable(colors) else colors
        for e in range(4):
            e2 = (e + 1) % 4
            faces.append((k * 4 + e, k2 * 4 + e, k2 * 4 + e2, k * 4 + e2))
            paints.append(tones[e])
    if not full:
        tones = colors(0) if callable(colors) else colors
        last = segments * 4
        faces.append((0, 1, 2, 3))
        faces.append((last + 3, last + 2, last + 1, last))
        paints.extend((tones[1], tones[1]))
    return mesh(name, vertices, faces, paints, loc, rot)


def dome(name, cx, cy, z, rx, ry, rz, sides, rows, paint, start=0.0, end=86.0, turn=None):
    """A latitude-longitude shell. paint(row, side) returns each face colour."""
    turn = math.pi / sides if turn is None else turn
    rings = []
    for j in range(rows + 1):
        phi = math.radians(start + (end - start) * j / rows)
        rings.append(ngon(rx * math.cos(phi), z + rz * math.sin(phi), sides, turn, cx, cy, ry * math.cos(phi)))
    colors = [tuple(paint(j, k) for k in range(sides)) for j in range(rows)]
    return _loft(name, rings, colors, bottom=paint(0, 0), top=paint(rows - 1, 0))


def ball(name, cx, cy, cz, r, sides, colors, rows=6):
    """A faceted sphere; colors cycles by row."""
    return dome(name, cx, cy, cz, r, r, r, sides, rows, lambda j, k: colors[j % len(colors)], -84, 84)


def octahedron(name, cx, cy, cz, r, colors, h=None):
    h = h or r * 1.25
    vertices = [(cx + r, cy, cz), (cx, cy + r, cz), (cx - r, cy, cz), (cx, cy - r, cz), (cx, cy, cz + h), (cx, cy, cz - h)]
    faces = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)]
    return mesh(name, vertices, faces, [colors[i % len(colors)] for i in range(8)])


def rock(name, cx, cy, z, rx, ry, levels, colors, top=None, angle=0):
    """Loft an irregular clipped outline through (dz, scale) levels."""
    rings = [_section(cx, cy, z + dz, rx * s, ry * s, angle, OUTLINE) for dz, s in levels]
    return _loft(name, rings, colors, bottom=colors[0][0], top=top or colors[-1][0])


# ── Meridian palette ────────────────────────────────────────────────────────

MESA = ("4E4D5F", "57556C", "48475A", "5E5B74")
BAND = "403F55"
GLINT = "67638A"
CAP, CAP_TOP = "C8C5DA", "D7D4E8"
BRASS, BRASS_DARK, BRASS_LIGHT = "C9A35A", "94753C", "E6C77E"
BRASS_RING = (BRASS_DARK, BRASS, BRASS_LIGHT, BRASS_DARK)
STONE = ("8A87A3", "77738F", "9A97B2")
DOME, DOME_RIB, SLIT = "DAD7EA", "BDB9D2", "2C2A3E"
GLOW = "EEE8FF"


def _mesa_ridge():
    """32 x 32 battlement: two low ledge shelves before three capped mesa walls."""
    capped_mass("Near shelf", -16.0, -1.2, -7.2, -2.4, [(5, MESA[1]), (5, MESA[2])], CAP, CAP_TOP)
    capped_mass("Low step", 0.6, 16.0, -7.0, -1.8, [(10, MESA[0]), (5, BAND)], CAP, CAP_TOP)
    capped_mass("West wall", -16.0, -3.6, -2.6, 7.0, [(15, MESA[2]), (5, BAND), (10, MESA[0])], CAP, CAP_TOP)
    capped_mass("Central wall", -4.4, 6.8, -2.2, 6.4, [(10, MESA[3]), (5, GLINT), (10, MESA[1])], CAP, CAP_TOP)
    capped_mass("East wall", 6.0, 16.0, -1.8, 7.0, [(10, MESA[1]), (5, BAND), (5, MESA[3]), (5, MESA[2])], CAP, CAP_TOP)
    # Fallen blocks at the toe break the base line.
    capped_mass("Toe block", -12.6, -8.2, -9.4, -7.2, [(2.5, MESA[0])], CAP, CAP_TOP, thickness=0.8, overhang=0.2)
    capped_mass("Toe block", 9.4, 12.8, -9.0, -7.0, [(1.8, MESA[3])], CAP, CAP_TOP, thickness=0.8, overhang=0.2)


def _butte_ridge():
    """A free-standing stepped butte for corners and the far skyline, open on all sides."""
    capped_mass("Butte foot", -9.0, 9.0, -8.0, 8.0, [(10, MESA[2]), (5, BAND)], CAP, CAP_TOP)
    capped_mass("Butte shaft", -6.5, 5.5, -5.5, 6.0, [(15, MESA[0]), (5, GLINT), (10, MESA[3])], CAP, CAP_TOP, z0=16.6)
    capped_mass("Butte shoulder", 3.0, 8.4, -4.0, 4.5, [(10, MESA[1])], CAP, CAP_TOP, z0=16.6)
    capped_mass("Butte crown", -4.5, 2.5, -3.5, 3.6, [(5, MESA[1])], CAP, CAP_TOP, z0=48.2)


def _crystal_rock(name, radius, height, salt=0):
    rock(
        name,
        0,
        0,
        0,
        radius,
        radius * 0.86,
        ((0, 0.86), (height * 0.55, 1.0), (height, 0.74)),
        [(MESA[2], MESA[0], MESA[1]), (MESA[3], MESA[1], CAP)],
        top=CAP,
        angle=salt,
    )


def _amethyst_cluster():
    _crystal_rock("Mesa stone matrix", 2.7, 1.3, 14)
    for i, (x, y, r, h, tip, tx, ty, yaw) in enumerate(
        (
            (0.0, 0.1, 0.95, 5.6, 1.7, 0, 3, 10),
            (1.45, 0.55, 0.62, 3.6, 1.1, 14, 22, 40),
            (-1.35, 0.3, 0.72, 4.2, 1.2, -16, -14, -15),
            (0.5, -1.25, 0.52, 2.8, 0.9, -24, 10, 70),
            (-0.6, 1.35, 0.46, 2.5, 0.8, 22, -12, 5),
            (1.95, -0.85, 0.36, 1.7, 0.6, -24, 30, 0),
            (-2.0, -0.8, 0.42, 1.9, 0.6, -18, -30, 0),
        )
    ):
        crystal(f"Amethyst crystal {i + 1}", (x, y, 0.9), r, h, tip, (tx, ty), yaw)


def _amethyst_spire():
    _crystal_rock("Mesa stone matrix", 3.8, 1.8, 30)
    for i, (x, y, r, h, tip, tx, ty, yaw) in enumerate(
        (
            (0.0, 0.2, 1.55, 11.5, 3.0, 0, 4, 0),
            (1.9, 0.9, 1.0, 7.0, 1.9, 12, 16, 25),
            (-1.9, 0.5, 0.95, 6.2, 1.7, -10, -15, -20),
            (0.6, -1.8, 0.75, 4.4, 1.3, -20, 8, 60),
            (-0.9, 1.9, 0.6, 3.6, 1.0, 20, -10, 15),
            (2.6, -1.0, 0.5, 2.6, 0.8, -22, 28, 0),
            (-2.8, -1.1, 0.55, 2.8, 0.8, -16, -32, 30),
            (1.2, 2.5, 0.42, 2.0, 0.6, 26, 18, 0),
        )
    ):
        crystal(f"Amethyst crystal {i + 1}", (x, y, 1.3), r, h, tip, (tx, ty), yaw)


def _armillary():
    box("Pedestal stone base", 0, 0, 0, 4.8, 4.8, 0.8, STONE[1], top=STONE[2])
    box("Pedestal stone plinth", 0, 0, 0.8, 3.7, 3.7, 1.1, STONE[0], top=STONE[2])
    column("Pedestal stone shaft", 0, 0, 1.9, 1.05, 0.85, 3.6, 8, (STONE[0], STONE[1]))
    box("Brass capital", 0, 0, 5.5, 2.6, 2.6, 0.55, BRASS_DARK, top=BRASS)
    centre = (0, 0, 9.4)
    # A half-meridian cradle rises from the capital to the horizon ring.
    band_ring("Brass cradle", 3.75, 0.42, 0.42, 10, BRASS_RING, centre, (90, 0, 0), arc=(200, 340))
    band_ring("Brass horizon ring", 3.55, 0.5, 0.3, 28, BRASS_RING, centre)
    band_ring("Brass meridian ring", 3.3, 0.34, 0.28, 28, BRASS_RING, centre, (90, 0, 0))
    band_ring("Brass colure ring", 3.1, 0.3, 0.26, 28, BRASS_RING, centre, (90, 0, 90))
    band_ring(
        "Brass zodiac band",
        3.0,
        0.62,
        0.22,
        28,
        lambda k: (BRASS_DARK, BRASS_LIGHT if k % 2 else BRASS, BRASS_LIGHT, BRASS_DARK),
        centre,
        (23.4, 0, 30),
    )
    rod = column("Brass polar rod", 0, 0, 0, 0.16, 0.16, 8.4, 6, (BRASS, BRASS_LIGHT))
    rod.location = (0, 0, 9.4)
    rod.rotation_euler = Euler((math.radians(-28), 0, 0), "XYZ")
    rod.location = Vector((0, 0, 9.4)) - rod.rotation_euler.to_matrix() @ Vector((0, 0, 4.2))
    ball("Star orb", 0, 0, 9.4, 0.85, 8, ("B9A6FF", "DDD3FF", "9A84F0", "EEE8FF"))
    octahedron("Brass star finial", 0, 0, 13.6, 0.55, (BRASS_LIGHT, BRASS, BRASS_DARK))


def _telescope_dome():
    box("Terrace stone plinth", 0, 0, 0, 12.6, 12.6, 1.2, STONE[1], top=STONE[2])
    column("Drum stone wall", 0, 0, 1.2, 5.4, 5.4, 4.4, 16, (DOME_RIB, "C9C5DC"), top=BRASS)
    box("Drum door", 0, -5.25, 1.2, 1.9, 0.6, 3.0, SLIT, top=BRASS_DARK)
    box("Brass door frame", 0, -5.3, 4.2, 2.6, 0.7, 0.4, BRASS)
    band_ring("Brass drum band", 5.55, 0.5, 0.45, 32, BRASS_RING, (0, 0, 5.4))

    def shell(row, side):
        if side == 0 and row < 7:
            return SLIT
        return DOME if side % 2 else DOME_RIB

    dome("Observatory dome", 0, 0, 5.6, 5.3, 5.3, 5.3, 16, 8, shell, 0, 84, turn=-math.pi / 2 - math.pi / 16)
    tube = column("Brass telescope tube", 0, 0, 0, 0.62, 0.78, 6.4, 8, (BRASS, BRASS_LIGHT, BRASS_DARK, BRASS))
    tilt = Euler((math.radians(52), 0, 0), "XYZ")
    tube.rotation_euler = tilt
    tube.location = Vector((0, 0.6, 7.2))
    band_ring("Brass lens collar", 0.86, 0.3, 0.5, 10, BRASS_RING,
              tuple(Vector((0, 0.6, 7.2)) + tilt.to_matrix() @ Vector((0, 0, 6.2))), (52, 0, 0))
    octahedron("Brass weather vane star", 0, 0, 11.4, 0.45, (BRASS_LIGHT, BRASS))


def _orrery_tower():
    capped_mass("Plinth course", -9.0, 9.0, -9.0, 9.0, [(5, MESA[0])], CAP, CAP_TOP)
    capped_mass("Upper plinth", -6.4, 6.4, -6.4, 6.4, [(5, MESA[3])], CAP, CAP_TOP, z0=6.6)
    shaft_z = 13.2
    column("Orrery stone shaft", 0, 0, shaft_z, 4.3, 3.6, 28, 8, ("8F8BAE", "7C7898"), top=BRASS_DARK)
    for k, z in enumerate((shaft_z + 0.2, shaft_z + 9.5, shaft_z + 19, shaft_z + 27.4)):
        r = 4.3 - 0.7 * (z - shaft_z) / 28
        column(f"Brass shaft band {k + 1}", 0, 0, z, r + 0.32, r + 0.3, 0.9, 8, (BRASS, BRASS_LIGHT, BRASS_DARK))
    # Luminous lancet windows on the four cardinal faces of the octagon.
    for k in range(4):
        a = math.pi / 2 * k
        for z in (shaft_z + 2.4, shaft_z + 11.8):
            r = (4.3 - 0.7 * (z + 2.8 - shaft_z) / 28) * math.cos(math.pi / 8) + 0.06
            window = box("Crystal lancet window", 0, 0, 0, 1.3, 0.2, 5.6, "B9A6FF", top=BRASS)
            window.location = (r * math.cos(a - math.pi / 2), r * math.sin(a - math.pi / 2), z)
            window.rotation_euler = Euler((0, 0, a), "XYZ")
    gallery = shaft_z + 28
    column("Brass gallery floor", 0, 0, gallery, 6.6, 6.9, 1.2, 8, (BRASS_DARK, BRASS), top=BRASS_LIGHT)
    band_ring("Brass gallery rail", 6.5, 0.3, 0.3, 24, BRASS_RING, (0, 0, gallery + 2.6))
    for k in range(8):
        a = math.tau * k / 8
        column("Brass rail post", 6.5 * math.cos(a), 6.5 * math.sin(a), gallery + 1.2, 0.18, 0.18, 1.4, 4, (BRASS,))
    column("Brass orrery spindle", 0, 0, gallery + 1.2, 1.1, 0.7, 18.5, 8, (BRASS, BRASS_LIGHT, BRASS_DARK))
    ball("Gold sun", 0, 0, gallery + 9.0, 3.0, 12, ("E3B54F", "F2D27A", "D19E3E", "F7E2A0"), rows=8)
    band_ring("Brass sun crown", 3.25, 0.4, 0.6, 16, BRASS_RING, (0, 0, gallery + 9.0))
    octahedron("Brass spire star", 0, 0, gallery + 21.6, 1.1, (BRASS_LIGHT, BRASS, BRASS_DARK), h=2.4)


def _orrery_ring():
    """One turning orrery ring centred on its own pivot; placements set scale and tilt."""
    band_ring(
        "Brass orbit ring",
        10.0,
        0.8,
        0.5,
        48,
        lambda k: (BRASS_DARK, BRASS_LIGHT if k % 6 == 0 else BRASS, BRASS_LIGHT, BRASS_DARK),
    )
    box("Brass orbit arm", 6.4, 0, -0.16, 7.2, 0.36, 0.32, BRASS_DARK, top=BRASS)
    box("Brass counter arm", -6.4, 0, -0.16, 7.2, 0.36, 0.32, BRASS_DARK, top=BRASS)
    ball("Crystal world", 10.0, 0, 0, 1.35, 10, ("9A84F0", "B9A6FF", "DDD3FF", "7259D0"))
    ball("Brass counterweight world", -10.0, 0, 0, 1.35, 10, (BRASS_DARK, BRASS, BRASS_LIGHT))
    ball("Pale moon", 10.0, 0, 2.15, 0.5, 6, (CAP, CAP_TOP, "AFAAC6"))
    # A pendant bead under the counterweight keeps the bounds centred on the pivot.
    ball("Brass pendant bead", -10.0, 0, -2.15, 0.5, 6, (BRASS, BRASS_DARK))


def _shard_rock():
    rings = []
    for dz, s in ((0.0, 1.0), (-1.6, 0.98), (-4.4, 0.78), (-7.6, 0.5), (-10.4, 0.24), (-12.2, 0.05)):
        rings.append(_section(0, 0, dz, 6.4 * s, 5.4 * s, 18, OUTLINE))
    rings.reverse()
    _loft(
        "Shard rock underside",
        rings,
        [(BAND,), (MESA[2], BAND), (MESA[0], MESA[2], MESA[1]), (MESA[3], MESA[0], MESA[1]), (MESA[1], MESA[3])],
        bottom=BAND,
        top=MESA[1],
    )
    rock("Shard cap stone", 0, 0, -0.05, 6.55, 5.55, ((0, 1.0), (0.9, 0.97), (1.3, 0.84)), [(CAP, CAP_TOP), (CAP_TOP,)], CAP_TOP, 18)
    for i, (x, y, r, h, tip, tx, ty) in enumerate(((0.6, 0.4, 1.1, 5.4, 1.6, 4, -6), (-2.4, 0.9, 0.7, 3.2, 1.0, -16, -12), (2.6, -1.3, 0.55, 2.4, 0.8, 20, 14))):
        crystal(f"Amethyst crystal {i + 1}", (x, y, 1.1), r, h, tip, (tx, ty), 20 * i)


def _gate_pier(side):
    half = 14.4
    inner, outer = side * half, side * (half + 9.0)
    x0, x1 = min(inner, outer), max(inner, outer)
    xc = (x0 + x1) / 2
    box("Pier foundation stone", xc, 0, 0, 9.8, 9.2, 2.4, MESA[2], top=CAP)
    box("Pier shaft", xc, 0, 2.4, 9.0, 8.4, 32.0, MESA[0])
    for z in (11.0, 21.0, 31.0):
        box("Brass pier band", xc, 0, z, 9.4, 8.8, 0.9, BRASS_DARK, top=BRASS_LIGHT, front=BRASS)
    for face in (-1, 1):
        # Star-chart rondels in lavender with a brass rim on both faces.
        y = face * 4.25
        box("Lavender chart panel", xc, y, 13.4, 5.4, 0.3, 6.6, CAP, top=CAP_TOP)
        band_ring("Brass chart rondel", 2.0, 0.34, 0.3, 16, BRASS_RING, (xc, y + face * 0.2, 16.7), (90, 0, 0))
        octahedron("Brass chart star", xc, y + face * 0.25, 16.7, 0.5, (BRASS_LIGHT, BRASS))
    box("Pier impost", xc, 0, 34.4, 10.4, 9.0, 1.4, CAP, top=CAP_TOP)


def _observatory_gate():
    for side in (-1, 1):
        _gate_pier(side)
    spring = 35.8
    # Brass voussoirs alternate with lavender keystones round the 28.8-stud arch.
    band_ring(
        "Brass arch ring",
        15.8,
        2.8,
        7.6,
        14,
        lambda k: (BRASS_DARK, BRASS if k % 2 else CAP, BRASS_LIGHT if k % 2 else CAP_TOP, BRASS_DARK),
        (0, 0, spring),
        (90, 0, 0),
        arc=(0, 180),
    )
    # Solid spandrels fill the corners between the arch's extrados and the frieze.
    for side in (-1, 1):
        spandrel("Spandrel", side, 23.4, spring, 17.0, 52.0, -3.5, 3.5, MESA[3])
    box("Frieze", 0, 0, 51.4, 49.6, 8.4, 6.4, MESA[2], top=MESA[2])
    for face in (-1, 1):
        box("Brass frieze plate", 0, face * 4.24, 52.4, 22.0, 0.12, 4.4, BRASS_DARK)
        for side in (-1, 1):
            octahedron("Brass frieze star", side * 17.4, face * 4.45, 54.6, 0.7, (BRASS_LIGHT, BRASS))
    box("Cornice cap", 0, 0, 57.8, 51.2, 9.4, 1.4, CAP, top=CAP_TOP)
    box("Crest plinth", 0, 0, 59.2, 9.0, 4.4, 1.6, MESA[0], top=CAP)
    band_ring("Brass crest ring", 3.7, 0.5, 0.6, 24, BRASS_RING, (0, 0, 64.6), (90, 0, 0))
    band_ring("Brass crest ecliptic", 3.3, 0.36, 0.3, 24, BRASS_RING, (0, 0, 64.6), (90, 0, 66))
    ball("Crest crystal orb", 0, 0, 64.6, 1.4, 10, ("9A84F0", "B9A6FF", "DDD3FF"))
    octahedron("Brass crest star", 0, 0, 69.4, 0.8, (BRASS_LIGHT, BRASS), h=1.4)


def _court_pylon():
    capped_mass("Pylon foot", -3.4, 3.4, -3.4, 3.4, [(5, MESA[2])], CAP, CAP_TOP)
    capped_mass("Pylon shaft", -2.4, 2.4, -2.4, 2.4, [(5, MESA[0]), (5, BAND), (5, MESA[3])], CAP, CAP_TOP, z0=6.6)
    box("Brass pylon collar", 0, 0, 23.2, 4.2, 4.2, 0.8, BRASS_DARK, top=BRASS)
    crystal("Amethyst finial crystal", (0, 0, 24.0), 1.05, 4.2, 1.6, (0, 0), 15)
    for k in range(4):
        a = math.pi / 2 * k + math.pi / 4
        crystal("Amethyst finial shard", (1.0 * math.cos(a), 1.0 * math.sin(a), 23.9), 0.42, 1.6, 0.6,
                (18 * math.sin(a), -18 * math.cos(a)), 0)


ASSETS = (
    ("MeridianMesaRidge", _mesa_ridge),
    ("MeridianButteRidge", _butte_ridge),
    ("MeridianAmethystCluster", _amethyst_cluster),
    ("MeridianAmethystSpire", _amethyst_spire),
    ("MeridianArmillary", _armillary),
    ("MeridianTelescopeDome", _telescope_dome),
    ("MeridianOrreryTower", _orrery_tower),
    ("MeridianOrreryRing", _orrery_ring),
    ("MeridianShardRock", _shard_rock),
    ("MeridianObservatoryGate", _observatory_gate),
    ("MeridianCourtPylon", _court_pylon),
)


def build_assets(kit):
    for name, build in ASSETS:
        kit.begin(name)
        build()
        kit.finish()
