"""ConductorPaint: the painted Blender family for World 1 zone 7, Conductor Terrace.

A storm relay on slate peaks. Coordinates are studs with Z up, the display front
toward -Y and a ground pivot at the origin, the same convention as BlockTerrain.
Names ending in Ridge or Talus receive the exporter's moulded-stud finish. The other
meshes take their finish from object names: "stone" courses, "brass" and "iron"
fittings, and "feather" vanes.

The layout constants below are read by tools/world_zones/conductor.py outside
Blender, so this module imports bpy helpers only inside the builders.

    blender -b --python-exit-code 1 --python tools/export_world_art.py -- ConductorPaint
"""

import math
import random

# ── Layout shared with the zone placement module ────────────────────────────
GATE_OPENING, GATE_HEIGHT = 28.8, 58
# (bottom z, height) of the recessed band sockets on ConductorColumn. The zone
# module lays cyan neon bands into these sockets.
COLUMN_BANDS = ((6.1, 0.9), (10.4, 0.9), (14.7, 0.9), (19.0, 0.9))
COLUMN_HEIGHT = 27.6
COLUMN_BAND_WIDTH = 4.95
# Cyan emitter slot on the front of the relay shield base: x, y, z, width, height.
SHIELD_EMITTER = (0.0, -1.83, 0.62, 4.2, 0.34)
MAST_HEIGHT = 32.0
CROWN_HEIGHT = 57.0

SLATE = ("434B5B", "4C5566", "566074", "5E687B")
DARK = ("3E4656", "485062", "38404F", "4F586A")
SCAR, SCAR_HOT = "C9D2DE", "E3E9F0"
CAP, CAP_TOP = "8F99A9", "AEB7C4"
BRASS, BRASS_HI, BRONZE = "D7B159", "E8C46C", "B08638"
IRON, IRON_HI, IRON_DK = "6F7888", "8792A3", "4E5766"
NAVY = "34445E"
FEATHER = ("E4E9EF", "C9D1DB", "AEB8C6")
SOCKET = "2A313E"


# ── Geometry helpers (shared with blender_bulwark_assets) ───────────────────
def solid(name, vertices, faces, colors):
    from blender_field_assets import _mesh

    if isinstance(colors, str):
        colors = [colors] * len(faces)
    return _mesh(name, vertices, faces, list(colors))


def box(name, x, y, z, w, d, h, color, top=None, bevel=0.0, taper=1.0, dx=0.0, dy=0.0, side=None):
    """A block from z to z+h. A narrow top bevel catches light without rounding the mass."""
    a, b = w / 2, d / 2
    ta, tb = a * taper, b * taper
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    rings = [[(x + u * a, y + v * b, z) for u, v in corners]]
    if bevel > 0:
        bv = min(bevel, h * 0.3, ta * 0.3, tb * 0.3)
        rings.append([(x + dx + u * ta, y + dy + v * tb, z + h - bv) for u, v in corners])
        rings.append([(x + dx + u * (ta - bv), y + dy + v * (tb - bv), z + h) for u, v in corners])
    else:
        rings.append([(x + dx + u * ta, y + dy + v * tb, z + h) for u, v in corners])
    vertices = [p for ring in rings for p in ring]
    faces = [(3, 2, 1, 0)]
    colors = [color]
    for r in range(len(rings) - 1):
        for i in range(4):
            j = (i + 1) % 4
            faces.append((r * 4 + i, r * 4 + j, (r + 1) * 4 + j, (r + 1) * 4 + i))
            colors.append((side or color) if r == 0 else (top or color))
    n = len(rings) - 1
    faces.append((n * 4, n * 4 + 1, n * 4 + 2, n * 4 + 3))
    colors.append(top or color)
    return solid(name, vertices, faces, colors)


def prism(name, x, y, z, h, r, color, sides=8, top_r=None, top=None, rot=None, side=None):
    """A vertical n-sided prism or tapered spire."""
    rot = math.pi / sides if rot is None else rot
    top_r = r if top_r is None else max(top_r, 0.03)
    rings = [
        [(x + rr * math.cos(rot + k * math.tau / sides), y + rr * math.sin(rot + k * math.tau / sides), zz)
         for k in range(sides)]
        for zz, rr in ((z, r), (z + h, top_r))
    ]
    vertices = rings[0] + rings[1]
    faces = [tuple(reversed(range(sides)))]
    faces += [(i, (i + 1) % sides, (i + 1) % sides + sides, i + sides) for i in range(sides)]
    faces.append(tuple(range(sides, 2 * sides)))
    return solid(name, vertices, faces, [color] + [side or color] * sides + [top or color])


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _unit(a):
    length = math.sqrt(sum(c * c for c in a)) or 1
    return tuple(c / length for c in a)


def strut(name, a, b, w, d, color, w_end=None, d_end=None):
    """A square beam between two points, optionally tapering toward b."""
    axis = _unit(_sub(b, a))
    ref = (0, 0, 1) if abs(axis[2]) < 0.95 else (1, 0, 0)
    u = _unit(_cross(axis, ref))
    v = _cross(axis, u)
    ends = ((a, w, d), (b, w if w_end is None else w_end, d if d_end is None else d_end))
    vertices = [
        tuple(p[i] + u[i] * cu * ww / 2 + v[i] * cv * dd / 2 for i in range(3))
        for p, ww, dd in ends
        for cu, cv in ((-1, -1), (1, -1), (1, 1), (-1, 1))
    ]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7)] + [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)]
    return solid(name, vertices, faces, color)


def plate(name, outline, y0, y1, color, back=None, side=None):
    """Extrude a counter-clockwise X-Z outline (seen from the front, -Y) from y0 back to y1."""
    n = len(outline)
    vertices = [(x, y0, z) for x, z in outline] + [(x, y1, z) for x, z in outline]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    return solid(name, vertices, faces, [color, back or color] + [side or color] * n)


def _pose(points, origin, yaw, tilt):
    """Tilt about X (leaning the top toward +Y), then turn about Z, then move to origin."""
    t, a = math.radians(tilt), math.radians(yaw)
    ct, st, ca, sa = math.cos(t), math.sin(t), math.cos(a), math.sin(a)
    result = []
    for x, y, z in points:
        y, z = y * ct + z * st, -y * st + z * ct
        x, y = x * ca - y * sa, x * sa + y * ca
        result.append((x + origin[0], y + origin[1], z + origin[2]))
    return result


def obox(name, origin, w, d, h, color, yaw=0.0, tilt=0.0, top=None):
    """A block standing on its own origin, leaned and turned as a whole."""
    a, b = w / 2, d / 2
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    points = [(u * a, v * b, z) for z in (0, h) for u, v in corners]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7)] + [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)]
    return solid(name, _pose(points, origin, yaw, tilt), faces, [color, top or color] + [color] * 4)


def oplate(name, outline, y0, y1, color, origin, yaw=0.0, tilt=0.0, back=None):
    """plate(), leaned and turned about its own origin."""
    n = len(outline)
    points = [(x, y0, z) for x, z in outline] + [(x, y1, z) for x, z in outline]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
    return solid(name, _pose(points, origin, yaw, tilt), faces, [color, back or color] + [color] * n)


def turned(outline, angle, cx, cz):
    c, s = math.cos(angle), math.sin(angle)
    return [(cx + x * c - z * s, cz + x * s + z * c) for x, z in outline]


def zigzag(name, points, y, w, depth, color):
    """A flat jagged line on a front face, as a chain of thin beams w wide on the face."""
    for a, b in zip(points, points[1:]):
        # For a beam in the X-Z plane strut()'s first width lies along Y (depth).
        strut(name, (a[0], y, a[1]), (b[0], y, b[1]), depth, w, color)


def face_scar(name, points, x, y, d, h, taper, retreat, course, color, w=0.9):
    """A pale scar that follows the front of a strata() mass as it recedes and narrows."""
    rows = max(1, round(h / course))
    ch = h / rows

    def front(z):
        t = min(max(z, 0), h) / h
        return y + (z / ch) * retreat - d * (1 - taper * 0.55 * t) / 2 - 0.25

    pts = [(px, front(pz), pz) for px, pz in points]
    count = len(pts) - 1
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        # The bolt narrows from its strike point toward the tail.
        w0 = w * (1 - 0.45 * i / count)
        strut(name, a, b, 0.8, w0, color, 0.8, w * (1 - 0.45 * (i + 1) / count))


def strata(name, x, y, z0, w, d, h, palette, cap=None, cap_top=None, course=6.4, seed=0,
           taper=0.0, retreat=0.12, block=6.2, ledges=False):
    """Stacked, slightly faceted slate courses. Each block is its own stud chart."""
    rng = random.Random(seed)
    rows = max(1, round(h / course))
    ch = h / rows
    for r in range(rows):
        t = r / rows
        cw = w * (1 - taper * t)
        cd = d * (1 - taper * 0.55 * t)
        count = max(1, round(cw / block))
        bw = cw / count
        last = r == rows - 1
        for k in range(count):
            bx = x - cw / 2 + (k + 0.5) * bw + rng.uniform(-0.22, 0.22)
            by = y + r * retreat + rng.uniform(-0.25, 0.2)
            color = palette[(r * 3 + k * 5 + seed) % len(palette)]
            box(name, bx, by, z0 + r * ch, bw + 0.08, cd + rng.uniform(-0.3, 0.1), ch,
                color, top=(cap if last else None), bevel=0.11)
            if last and cap:
                box(name + " cap", bx, by, z0 + h, bw - 0.2, cd - 0.5, 0.45, cap, top=cap_top or cap, bevel=0.08)
            elif ledges and cap:
                # A pale ledge on every course shows each inward step of a tapering peak.
                box(name + " ledge", bx, by, z0 + (r + 1) * ch - 0.3, bw + 0.2, cd + 0.2, 0.42, cap, top=cap_top or cap,
                    bevel=0.06)


# ── ConductorRidge: the slate battlement for field edges and court rims ─────
def _ridge():
    # Five overlapping square masses on the BlockTerrain 32 × 32 footprint.
    masses = (
        (-10.2, 1.4, 11.6, 11.2, 27.6, 3),
        (0.6, 2.4, 11.2, 9.2, 31.55, 7),
        (10.2, 1.9, 11.6, 10.0, 22.4, 11),
        (-8.6, -3.9, 14.8, 6.2, 12.6, 5),
        (11.3, -3.7, 9.4, 6.6, 7.6, 2),
    )
    for i, (x, y, w, d, h, seed) in enumerate(masses):
        box("Mortar core", x, y + 0.25, 0, w - 0.4, d - 0.9, h - 0.3, DARK[2])
        strata("Slate course", x, y, 0, w, d, h, SLATE if i % 2 == 0 else SLATE[1:] + SLATE[:1],
               CAP, CAP_TOP, seed=seed)
    # Pale lightning scars run down the deep face, the zone's identifying mark.
    face_scar("Strike scar", [(-0.8, 31.0), (1.6, 27.8), (-0.4, 26.2), (2.4, 22.4), (0.4, 20.8), (3.0, 16.4),
                              (1.0, 14.6), (2.8, 11.0)], 0.6, 2.4, 9.2, 31.55, 0, 0.12, 6.4, SCAR, 1.0)
    face_scar("Strike scar fork", [(2.4, 22.4), (4.6, 20.2), (3.8, 18.6), (5.3, 16.6)], 0.6, 2.4, 9.2, 31.55,
              0, 0.12, 6.4, SCAR_HOT, 0.62)
    face_scar("Strike scar", [(-12.8, 27.0), (-10.6, 24.2), (-12.2, 22.6), (-9.8, 19.0), (-11.4, 17.4),
                              (-10.0, 14.2)], -10.2, 1.4, 11.2, 27.6, 0, 0.12, 6.4, SCAR, 0.8)


# ── ConductorScreeRidge: a second, unscarred battlement massing ───────────
def _scree():
    masses = (
        (-9.8, 2.0, 12.4, 10.4, 30.0, 31),
        (2.2, 1.0, 10.6, 11.4, 25.6, 37),
        (11.0, 2.6, 10.0, 9.0, 31.55, 41),
        (-3.0, -4.2, 13.0, 5.6, 9.6, 43),
        (-13.2, -3.6, 5.6, 6.4, 15.0, 47),
    )
    for i, (x, y, w, d, h, seed) in enumerate(masses):
        box("Mortar core", x, y + 0.25, 0, w - 0.4, d - 0.9, h - 0.3, DARK[2])
        strata("Slate course", x, y, 0, w, d, h, SLATE[2:] + SLATE[:2] if i % 2 else SLATE, CAP, CAP_TOP, seed=seed)


# ── ConductorPeakRidge: the storm-dark skyline peaks ────────────────────────
def _peak():
    # Broad-shouldered spires and foothills, 60 studs tall, so skyline placements stay
    # near unit vertical scale and keep square studs.
    peaks = (
        (-6.5, 2.6, 19.0, 15.0, 60.0, 0.90, 13),
        (8.6, 3.4, 14.8, 12.4, 44.0, 0.86, 17),
        (13.4, -2.0, 5.2, 7.0, 24.0, 0.60, 29),
        (-1.0, -4.4, 15.0, 7.2, 18.0, 0.50, 19),
        (-12.4, -4.6, 7.2, 6.2, 12.0, 0.35, 23),
    )
    for x, y, w, d, h, taper, seed in peaks:
        # The hidden core narrows with the courses, so it never shows above them.
        box("Mortar core", x, y + 0.3, 0, w - 0.8, d * 0.75, h * 0.96, DARK[2], taper=max(0.06, 1 - taper))
        strata("Storm slate course", x, y, 0, w, d, h, DARK, "818B99", "A3ACB9",
               course=6.0, seed=seed, taper=taper, retreat=0.18, block=5.8, ledges=True)
    face_scar("Strike scar", [(-6.2, 56.0), (-4.8, 51.5), (-6.6, 49.5), (-4.2, 44.0), (-7.0, 41.6), (-4.4, 35.8),
                              (-7.4, 33.0), (-4.8, 27.0), (-7.6, 24.2), (-5.4, 19.0)],
              -6.5, 2.6, 15.0, 60.0, 0.90, 0.18, 6.0, SCAR, 1.15)
    face_scar("Strike scar fork", [(-4.2, 44.0), (-3.2, 41.0), (-4.4, 39.2), (-3.4, 35.6)], -6.5, 2.6, 15.0, 60.0,
              0.90, 0.18, 6.0, SCAR_HOT, 0.7)
    face_scar("Strike scar", [(9.2, 40.4), (7.4, 38.0), (10.0, 35.6), (7.6, 30.4), (10.2, 27.8), (8.2, 22.0)],
              8.6, 3.4, 12.4, 44.0, 0.86, 0.18, 6.0, SCAR_HOT, 0.9)


# ── ConductorTalus: split slate rubble ──────────────────────────────────────
def _talus():
    blocks = (
        (-1.4, 0.4, 0, 3.6, 3.0, 2.6, 0, 0.0),
        (1.7, -0.5, 0, 2.6, 2.4, 1.9, 2, 0.35),
        (0.2, 1.4, 2.4, 2.6, 2.2, 1.6, 1, -0.3),
        (-2.9, -1.4, 0, 1.6, 1.4, 1.1, 3, 0.2),
        (2.9, 1.3, 0, 1.4, 1.5, 0.9, 1, 0.0),
    )
    for x, y, z, w, d, h, c, lean in blocks:
        box("Split slate", x, y, z, w, d, h, SLATE[c], top=CAP if h > 1.5 else None, bevel=0.12, dx=lean)
    zigzag("Strike scar", [(-2.4, 2.2), (-1.4, 1.4), (-2.2, 0.6)], -1.14, 0.35, 0.18, SCAR)


# ── ConductorMast: lightning conductor with brass insulators ────────────────
def _insulator(x, y, z, count, r, pitch=0.5):
    prism("Brass insulator core", x, y, z, count * pitch, r * 0.62, BRONZE)
    for k in range(count):
        prism("Brass insulator skirt", x, y, z + k * pitch + 0.06, 0.3, r, (BRASS, BRASS_HI)[k % 2])


def _mast():
    box("Plinth stone", 0, 0, 0, 4.6, 4.6, 1.0, SLATE[0], top=SLATE[2], bevel=0.1)
    box("Plinth stone", 0, 0, 1.0, 3.6, 3.6, 0.8, SLATE[3], bevel=0.08)
    box("Brass ground band", 0, 0, 1.8, 3.8, 3.8, 0.24, BRASS)
    for i, (z0, z1, w) in enumerate(((2.04, 12.0, 1.3), (12.6, 22.0, 1.1), (22.6, 29.2, 0.9))):
        box("Iron mast section", 0, 0, z0, w, w, z1 - z0, IRON if i % 2 == 0 else IRON_HI)
        box("Iron collar", 0, 0, z1, w + 0.55, w + 0.55, 0.6, IRON_DK, bevel=0.06)
    for z, count in ((6.4, 4), (16.6, 4), (24.0, 3)):
        _insulator(0, 0, z, count, 1.12)
    box("Iron crossarm", 0, 0, 26.6, 7.4, 0.7, 0.7, IRON_DK)
    for side in (-1, 1):
        x = side * 3.3
        for k in range(3):
            prism("Brass insulator bell", x, 0, 26.1 - k * 0.42, 0.28, 0.58 - k * 0.06, (BRASS, BRASS_HI)[k % 2])
        prism("Brass bell stem", x, 0, 24.9, 1.7, 0.18, BRONZE)
        strut("Brass ground lead", (x, 0, 25.0), (side * 0.5, 0, 22.2), 0.16, 0.16, BRONZE)
    prism("Brass finial", 0, 0, 29.8, 2.2, 0.48, BRASS_HI, top_r=0.08)
    strut("Brass ground strap", (0.55, -0.55, 2.04), (1.6, -1.6, 1.8), 0.22, 0.12, BRONZE)


# ── ConductorRelayShield: winged relay shield on a short base ───────────────
def _shield():
    box("Base stone", 0, 0, 0, 6.6, 3.6, 0.9, SLATE[0], top=SLATE[2], bevel=0.1)
    box("Base stone", 0, 0.1, 0.9, 5.0, 2.8, 0.75, SLATE[3], bevel=0.08)
    x, y, z, w, h = SHIELD_EMITTER
    box("Emitter socket", x, y + 0.08, z - 0.08, w + 0.4, 0.2, h + 0.16, SOCKET)
    box("Brass base trim", 0, -1.42, 1.5, 5.2, 0.16, 0.22, BRASS)
    box("Iron relay post", 0, 0.25, 1.65, 1.0, 1.0, 3.6, IRON)
    box("Iron collar", 0, 0.25, 4.9, 1.4, 1.4, 0.4, IRON_DK)
    kite = [(-2.3, 8.9), (-2.45, 6.4), (-1.6, 4.6), (0.0, 3.25), (1.6, 4.6), (2.45, 6.4), (2.3, 8.9),
            (0.0, 9.45)]
    rim = [(x * 1.16, 6.35 + (z - 6.35) * 1.12) for x, z in kite]
    plate("Brass shield rim", rim, -0.18, 0.18, BRASS, back=BRONZE)
    plate("Relay shield enamel", kite, -0.62, -0.18, NAVY, side=IRON_DK)
    bolt = [(0.35, 8.6), (-0.95, 6.3), (-0.05, 6.3), (-0.6, 4.2), (1.0, 6.85), (0.1, 6.85), (0.75, 8.6)]
    plate("Brass bolt emblem", bolt, -0.8, -0.6, BRASS_HI)
    for side in (-1, 1):
        # A swept wing of five stepped vanes behind the shield shoulder.
        root_x, root_z = side * 1.9, 8.1
        strut("Iron wing arm", (side * 1.2, 0.35, 7.4), (side * 6.9, 0.65, 11.4), 0.55, 0.5, IRON_HI)
        for k in range(7):
            length = 7.0 - k * 0.62
            width = 1.3 - k * 0.06
            angle = math.radians(8 + k * 11.5)
            vane = [(0, -width / 2), (length * 0.82, -width / 2), (length, 0), (length * 0.82, width / 2),
                    (0, width / 2)]
            if side < 0:
                vane = [(-a, b) for a, b in reversed(vane)]
                angle = -angle
            outline = turned(vane, angle, root_x + side * k * 0.3, root_z - k * 0.42)
            y = 0.25 + k * 0.17
            plate("Wing feather", outline, y, y + 0.3, FEATHER[k % 3], side=FEATHER[2])


# ── ConductorCoil: a capacitor coil on an octagonal footing ─────────────────
def _coil():
    prism("Footing stone", 0, 0, 0, 1.0, 2.7, SLATE[0], top=SLATE[2])
    prism("Footing stone", 0, 0, 1.0, 0.8, 2.1, SLATE[3])
    prism("Coil former stone", 0, 0, 1.8, 5.6, 0.85, "4E5A70")
    for k in range(6):
        prism("Brass coil winding", 0, 0, 2.3 + k * 0.82, 0.34, 1.55 - k * 0.07, (BRASS, BRASS_HI)[k % 2])
    for k in range(8):
        a, b = k * math.tau / 8, (k + 1) * math.tau / 8
        p = (2.05 * math.cos(a), 2.05 * math.sin(a), 7.85)
        q = (2.05 * math.cos(b), 2.05 * math.sin(b), 7.85)
        strut("Iron toroid", p, q, 0.85, 0.85, IRON_HI)
    for k in range(4):
        a = k * math.tau / 4 + math.pi / 8
        strut("Iron toroid spoke", (0, 0, 7.75), (1.9 * math.cos(a), 1.9 * math.sin(a), 7.85), 0.3, 0.3, IRON_DK)
    prism("Brass discharge knob", 0, 0, 7.4, 1.2, 0.5, BRASS_HI, top_r=0.2)


# ── ConductorCabinet: relay cabinet with brass doors and terminals ──────────
def _cabinet():
    box("Plinth stone", 0, 0, 0, 6.4, 3.4, 0.6, SLATE[0], bevel=0.08)
    box("Cabinet enamel", 0, 0, 0.6, 5.6, 2.6, 4.6, "4B5568", top="5D687C", bevel=0.12)
    for side in (-1, 1):
        box("Brass door panel", side * 1.38, -1.36, 1.2, 2.4, 0.14, 3.5, BRASS if side < 0 else BRASS_HI)
        box("Iron door hinge", side * 2.62, -1.42, 2.6, 0.2, 0.16, 1.2, IRON_DK)
        for k in range(3):
            box("Iron vent slat", side * 2.86, 0, 1.6 + k * 0.7, 0.12, 1.8, 0.24, IRON_DK)
    box("Iron latch bar", 0, -1.46, 2.95, 0.5, 0.18, 0.9, IRON_DK)
    for x in (-1.8, 0, 1.8):
        _insulator(x, 0.2, 5.2, 3, 0.5, 0.42)
        prism("Brass terminal", x, 0.2, 6.46, 0.5, 0.22, BRASS_HI, top_r=0.1)


# ── ConductorColumn: the court's cyan-banded column ─────────────────────────
def _column():
    box("Plinth stone", 0, 0, 0, 7.0, 7.0, 1.2, SLATE[0], top=SLATE[2], bevel=0.12)
    box("Plinth stone", 0, 0, 1.2, 6.0, 6.0, 1.0, SLATE[3], bevel=0.1)
    box("Brass plinth band", 0, 0, 2.2, 6.2, 6.2, 0.3, BRASS)
    z = 2.5
    for i, (band_z, band_h) in enumerate(COLUMN_BANDS + ((COLUMN_HEIGHT - 3.6, 0),)):
        box("Column stone course", 0, 0, z, 4.6, 4.6, band_z - z, SLATE[(i + 1) % 4], bevel=0.06)
        if band_h:
            box("Band socket", 0, 0, band_z, 4.8, 4.8, band_h, SOCKET)
        z = band_z + band_h
    box("Brass capital band", 0, 0, z, 5.4, 5.4, 0.4, BRASS)
    box("Capital stone", 0, 0, z + 0.4, 6.2, 6.2, 1.0, SLATE[2], top=CAP, bevel=0.12)
    box("Capital stone", 0, 0, z + 1.4, 5.0, 5.0, 0.8, SLATE[0], top=CAP_TOP, bevel=0.1)
    prism("Brass finial", 0, 0, z + 2.2, 1.2, 0.5, BRASS_HI, top_r=0.12)


# ── ConductorCrown: the relay crown landmark ────────────────────────────────
def _crown():
    for i, (w, h, z) in enumerate(((16, 2.0, 0), (13, 1.6, 2.0), (10, 1.4, 3.6))):
        box("Footing stone", 0, 0, z, w, w, h, SLATE[i], top=SLATE[(i + 2) % 4], bevel=0.14)
    box("Brass footing band", 0, 0, 3.4, 13.2, 13.2, 0.3, BRASS)
    base, top, z0, z1 = 4.4, 1.5, 5.0, 40.0
    legs = []
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        legs.append(((sx * base, sy * base, z0), (sx * top, sy * top, z1)))
        strut("Iron lattice leg", (sx * base, sy * base, z0), (sx * top, sy * top, z1), 1.1, 1.1, IRON)

    def at(leg, t):
        a, b = leg
        return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

    levels = (0.0, 0.22, 0.44, 0.64, 0.82, 1.0)
    for li, t in enumerate(levels[:-1]):
        u = levels[li + 1]
        for k in range(4):
            a, b = legs[k], legs[(k + 1) % 4]
            strut("Iron lattice ring", at(a, u), at(b, u), 0.5, 0.5, IRON_DK)
            strut("Iron lattice brace", at(a, t), at(b, u), 0.36, 0.36, IRON_HI)
            strut("Iron lattice brace", at(b, t), at(a, u), 0.36, 0.36, IRON_HI)
    prism("Relay deck stone", 0, 0, 23.6, 0.7, 6.4, SLATE[2], top=SLATE[3])
    for k in range(8):
        a, b = k * math.tau / 8 + math.pi / 8, (k + 1) * math.tau / 8 + math.pi / 8
        strut("Brass deck rail", (6.0 * math.cos(a), 6.0 * math.sin(a), 25.6),
              (6.0 * math.cos(b), 6.0 * math.sin(b), 25.6), 0.3, 0.3, BRASS)
        strut("Iron rail post", (6.0 * math.cos(a), 6.0 * math.sin(a), 24.3),
              (6.0 * math.cos(a), 6.0 * math.sin(a), 25.6), 0.25, 0.25, IRON_DK)
    for z in (12.0, 31.0):
        _insulator(0, 0, z, 5, 1.0)
    prism("Brass collar", 0, 0, 40.0, 1.4, 2.7, BRONZE, top_r=2.4)
    # Eight brass tines splay from an octagonal ring around the discharge mast.
    ring, tip = 4.4, 6.6
    for k in range(8):
        a, b = k * math.tau / 8, (k + 1) * math.tau / 8
        strut("Brass coronet ring", (ring * math.cos(a), ring * math.sin(a), 43.2),
              (ring * math.cos(b), ring * math.sin(b), 43.2), 0.9, 0.9, BRASS)
        strut("Brass coronet strut", (2.0 * math.cos(a), 2.0 * math.sin(a), 41.4),
              (ring * math.cos(a), ring * math.sin(a), 43.2), 0.5, 0.5, BRONZE)
        tall = 9.6 if k % 2 == 0 else 7.2
        strut("Brass coronet tine", (ring * math.cos(a), ring * math.sin(a), 43.2),
              (tip * math.cos(a), tip * math.sin(a), 43.2 + tall), 0.7, 0.7, BRASS_HI, 0.16, 0.16)
    prism("Brass discharge mast", 0, 0, 41.4, 13.6, 0.55, BRASS, top_r=0.32)
    for k, z in enumerate((45.4, 48.0, 50.6)):
        prism("Brass coil winding", 0, 0, z, 0.36, 1.25 - k * 0.2, BRASS_HI)
    prism("Iron discharge ball", 0, 0, 55.0, 1.0, 0.8, IRON_HI, sides=8)
    prism("Iron discharge ball", 0, 0, 56.0, 0.6, 0.8, IRON_HI, top_r=0.3)
    zigzag("Brass bolt emblem", [(-1.2, 37.6), (0.9, 35.2), (-0.7, 33.4), (1.1, 31.0)], -1.95, 0.42, 0.2, BRASS_HI)


# ── ConductorGate: the warm brass onward gate ───────────────────────────────
def _gate():
    half = GATE_OPENING / 2
    top = GATE_HEIGHT - 10.5
    # Warm bronze-and-brass masonry, the brightest warm object in the zone.
    stone = ("A88A57", "BC9C62", "967A4C")
    socket, cream = "4A3D2A", "F6E3A6"
    for side in (-1, 1):
        cx = side * (half + 4.5)
        box("Foundation stone", side * (half + 4.65), 0, 0, 9.3, 9.0, 2.3, DARK[3], top=SLATE[2], bevel=0.1)
        box("Brass plinth", cx, 0, 2.3, 9.0, 8.5, 1.5, BRONZE, top=BRASS, bevel=0.1)
        box("Mortar core", cx, 0, 3.8, 8.5, 7.7, top - 3.8, socket)
        for i, (lo, hi) in enumerate(((0, 0.21), (0.21, 0.46), (0.46, 0.73), (0.73, 1))):
            bottom = 3.8 + lo * (top - 3.8)
            h = (hi - lo) * (top - 3.8) - 0.32
            splits = (0, 0.42 + 0.14 * (i % 3), 1) if i % 2 else (0, 1)
            for j, (a, b) in enumerate(zip(splits, splits[1:])):
                w = 8.86 * (b - a) - 0.08
                x = side * (half + 0.08 + 8.86 * (a + b) / 2)
                box("Jamb stone", x, 0, bottom, w, 8.04, h, stone[(i + j) % 3], bevel=0.08)
            box("Brass jamb band", cx, 0, bottom + h, 9.04, 8.22, 0.32, BRASS)
        for face in (-1, 1):
            for h in (6.5, 13.5, 20.5):
                x = side * (half + (3.55 if h == 13.5 else 2.30))
                box("Register socket", x, face * 4.07, h - 0.96, 1.92, 0.16, 1.92, socket)
        # Warm brass reveals frame the opening for the next region's colour.
        box("Brass reveal", side * (half + 0.12), 0, 2.3, 0.3, 8.3, top - 2.3, BRASS_HI)
        box("Shoulder stone", side * (half + 5.1), 0, top, 10.2, 8.34, 1.05, stone[2])
        box("Brass corbel", side * (half + 5.65), 0, top + 1.05, 11.3, 8.65, 1.45, BRASS, top=BRASS_HI)
    bottom = GATE_HEIGHT - 8
    box("Lintel soffit stone", 0, 0, bottom, 2 * (half + 10.2), 7.25, 1.12, socket)
    width = 2 * (half + 10.85)
    box("Mortar core", 0, 0, bottom + 1.12, width - 0.2, 7.6, 5.98, socket)
    cuts = (0, 0.17, 0.36, 0.64, 0.83, 1)
    for i, (a, b) in enumerate(zip(cuts, cuts[1:])):
        box("Lintel stone", (a + b - 1) * width / 2, 0, bottom + 1.12, (b - a) * width - 0.12, 8.12, 5.98,
            (stone[i % 3], BRASS)[i in (1, 3)], bevel=0.08)
    box("Brass cap slab", 0, 0, GATE_HEIGHT - 0.9, 2 * (half + 11.4), 8.68, 0.9, BRASS, top=BRASS_HI)
    for face in (-1, 1):
        box("Sign mounting stone", 0, face * 4.11, GATE_HEIGHT - 6.23, 20, 0.17, 4.02, socket)
        for side in (-1, 1):
            # A brass lightning frieze runs out from the sign toward each pier.
            pts = [(side * 11.0, 54.9), (side * 13.4, 52.6), (side * 15.8, 55.0), (side * 18.2, 52.6),
                   (side * 20.6, 55.0), (side * 23.0, 52.6)]
            zigzag("Brass frieze", pts, face * 4.2, 0.62, 0.22, cream)
    # Crest: a fan of brass rays over the keystone and two insulator finials.
    for k in range(7):
        a = math.radians(90 + (k - 3) * 17)
        length = (8.6, 7.0, 5.8)[abs(k - 3) % 3] if k != 3 else 10.2
        strut("Brass crest ray", (0, -0.6, GATE_HEIGHT - 0.2),
              (length * math.cos(a), -0.6, GATE_HEIGHT + length * math.sin(a)), 0.6, 1.0, BRASS, 0.3, 0.2)
    prism("Brass crest boss", 0, -0.6, GATE_HEIGHT - 0.2, 1.4, 1.9, BRASS_HI, top_r=1.2, rot=0)
    for side in (-1, 1):
        x = side * (half + 8.8)
        box("Finial stone", x, 0, GATE_HEIGHT, 3.2, 3.2, 1.2, stone[0], top=BRASS, bevel=0.1)
        _insulator(x, 0, GATE_HEIGHT + 1.2, 4, 1.0)
        prism("Brass finial", x, 0, GATE_HEIGHT + 3.2, 3.8, 0.42, BRASS_HI, top_r=0.08)


def build_assets(kit):
    for name, painter in (
        ("ConductorRidge", _ridge),
        ("ConductorScreeRidge", _scree),
        ("ConductorPeakRidge", _peak),
        ("ConductorTalus", _talus),
        ("ConductorMast", _mast),
        ("ConductorRelayShield", _shield),
        ("ConductorCoil", _coil),
        ("ConductorCabinet", _cabinet),
        ("ConductorColumn", _column),
        ("ConductorCrown", _crown),
        ("ConductorGate", _gate),
    ):
        kit.begin(name)
        painter()
        kit.finish()
