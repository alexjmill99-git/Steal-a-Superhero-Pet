"""BulwarkPaint: the painted Blender family for World 1 zone 8, Bulwark Span.

An authored design (no footage): a besieged stone causeway over a misty gorge.
Studs, Z up, display front toward -Y, ground pivot at the origin. Names ending in
Ridge or Talus receive the exporter's moulded-stud finish; the other meshes take
"stone", "iron", "timber" and "cloth" finishes from their object names.

The layout constants are read by tools/world_zones/bulwark.py outside Blender, so
this module imports bpy helpers only inside the builders.

    blender -b --python-exit-code 1 --python tools/export_world_art.py -- BulwarkPaint
"""

import math

# ── Layout shared with the zone placement module ────────────────────────────
GATE_OPENING, GATE_HEIGHT = 28.8, 58
WALL_WALK = 25.9          # BulwarkWallRidge wall-walk height before scaling
# Coal beds: x, y, z of the bowl's top face and the bed radius. Neon coals sit just above.
TOWER_BRAZIER = (0.0, 0.0, 35.15, 1.55)
BRAZIER_COALS = (0.0, 0.0, 4.95, 1.45)
PIER_SCONCE = (0.0, -4.3, 13.15, 0.75)
KEEP_BRAZIER = (13.0, 0.0, 45.75, 1.6)
SHIELD_RACK_WIDTH = 7.4

# Palette from the design brief: slate 756F67, iron 3E3B3A, mortar 58534D,
# amber F5C04F and banner navy 2E4A7A. No rose-red anywhere in permanent dressing.
STONE = ("8A837A", "958E84", "7E776E", "9C9488")
ROUGH = ("6A645D", "5E5852", "736C64", "56514B")
HAZE = ("8F887E", "9A9388", "847D74")
MORTAR, CAP, CAP_TOP = "58534D", "B1AA9E", "C4BDB0"
IRON, IRON_HI, IRON_DK = "3E3B3A", "57524F", "2C2A29"
AMBER, AMBER_DK, EMBER = "F5C04F", "D9A441", "6B3A22"
NAVY, NAVY_DK = "2E4A7A", "24395F"
TIMBER, TIMBER_DK = "7A5A43", "62483A"
SLIT = "2B2724"


def _kit():
    import blender_conductor_assets as k
    return k


def ashlar(name, x, y, z0, w, d, h, palette, unit=(6.0, 5.0), seed=0, cap=None, cap_top=None):
    """Running-bond ashlar over a mortar core; each block is its own stud chart."""
    k = _kit()
    k.box(name.split()[0] + " mortar core", x, y + 0.2, z0, w - 0.3, d - 0.6, h - 0.05, MORTAR)
    rows = max(1, round(h / unit[1]))
    ch = h / rows
    for r in range(rows):
        count = max(1, round(w / unit[0]))
        bw = w / count
        edges = [x - w / 2 + bw * i for i in range(count + 1)]
        if r % 2:
            edges = [edges[0]] + [e + bw / 2 for e in edges[:-1]] + [edges[-1]]
            edges = sorted(set(min(max(e, edges[0]), edges[-1]) for e in edges))
        for i, (a, b) in enumerate(zip(edges, edges[1:])):
            if b - a < 0.4:
                continue
            last = r == rows - 1
            color = palette[(r * 5 + i * 3 + seed) % len(palette)]
            relief = ((r * 7 + i * 11 + seed) % 5 - 2) * 0.07
            k.box(name, (a + b) / 2, y + relief, z0 + r * ch + 0.06, b - a - 0.16, d, ch - 0.12, color,
                  top=(cap if last and cap else None), bevel=0.1)
    if cap:
        k.box(name.split()[0] + " cap", x, y, z0 + h, w + 0.3, d + 0.3, 0.7, cap, top=cap_top or cap, bevel=0.1)


def merlons(name, x0, x1, y, z, depth, height=3.4, width=3.3, gap=2.1, palette=STONE):
    k = _kit()
    count = max(1, round((x1 - x0 + gap) / (width + gap)))
    pitch = (x1 - x0) / count
    for i in range(count):
        cx = x0 + (i + 0.5) * pitch
        k.box(name, cx, y, z, pitch - gap, depth, height, palette[i % len(palette)], bevel=0.1)
        k.box(name + " cap", cx, y, z + height, pitch - gap + 0.35, depth + 0.35, 0.45, CAP, top=CAP_TOP,
              bevel=0.06)


def slit(x, y, z, h=3.2, w=0.7):
    _kit().box("Arrow slit", x, y, z, w, 0.18, h, SLIT)


# ── BulwarkWallRidge: crenellated curtain wall on the 32 × 32 footprint ─────
def _wall():
    k = _kit()
    ashlar("Plinth ashlar", 0, 0.6, 0, 32.4, 12.2, 4.4, ROUGH, unit=(6.4, 4.4), seed=1)
    k.box("Batter course", 0, 0.4, 4.4, 32.2, 11.0, 0.8, STONE[2], top=CAP, bevel=0.12)
    ashlar("Wall ashlar", 0, 0.6, 5.2, 32.0, 9.8, 20.7, STONE, unit=(6.4, 5.2), seed=3)
    k.box("String course", 0, 0.4, 25.0, 32.4, 10.4, 0.9, CAP, top=CAP_TOP, bevel=0.1)
    # The parapet faces the path; the wall-walk lies behind it.
    ashlar("Parapet ashlar", 0, -3.5, 25.9, 32.0, 2.8, 2.6, STONE[1:], unit=(6.4, 2.6), seed=5)
    k.box("Wall walk", 0, 2.4, 25.9, 31.8, 7.2, 0.35, MORTAR)
    merlons("Merlon ashlar", -16, 16, -3.5, 28.5, 2.8)
    for x in (-8.0, 8.0):
        slit(x, -4.32, 13.0)
        slit(x, -4.32, 20.2, 2.4)
    for x in (-13.3, 0.0, 13.3):
        k.box("Corbel ashlar", x, -4.75, 23.6, 1.6, 0.9, 1.4, STONE[3], bevel=0.06)


# ── BulwarkParapetRidge: the causeway's low crenellated parapet ─────────────
PARAPET_FRONT = -4.6       # front face (toward the path) before scaling


def _parapet():
    k = _kit()
    ashlar("Plinth ashlar", 0, 0.4, 0, 32.4, 10.0, 3.0, ROUGH, unit=(6.4, 3.0), seed=2)
    ashlar("Wall ashlar", 0, 0.6, 3.0, 32.0, 9.0, 7.6, STONE, unit=(6.4, 3.8), seed=4)
    k.box("String course", 0, 0.5, 10.6, 32.4, 9.6, 0.6, CAP, top=CAP_TOP, bevel=0.08)
    ashlar("Parapet ashlar", 0, -2.95, 11.2, 32.0, 2.3, 1.7, STONE[1:], unit=(6.4, 1.7), seed=6)
    k.box("Wall walk", 0, 2.4, 11.2, 31.8, 5.6, 0.3, MORTAR)
    merlons("Merlon ashlar", -16, 16, -2.95, 12.9, 2.3, height=2.8, width=3.2, gap=2.0)
    for x in (-10.7, 0.0, 10.7):
        slit(x, -3.98, 4.6, 2.6, 0.6)
    for x in (-5.35, 5.35):
        k.box("Drain spout stone", x, -4.35, 9.4, 0.9, 0.9, 0.7, STONE[3], bevel=0.05)


# ── BulwarkGorgeRidge: rough substructure dropping into the gorge ───────────
def _gorge():
    k = _kit()
    masses = (
        (-9.6, 1.0, 13.2, 14.0, 32.0, 0.12, 4),
        (4.2, 2.2, 14.4, 12.0, 27.2, 0.10, 8),
        (12.0, -2.6, 8.4, 8.8, 18.4, 0.18, 12),
        (-4.0, -4.6, 12.6, 6.6, 10.8, 0.15, 6),
    )
    for x, y, w, d, h, taper, seed in masses:
        k.box("Mortar core", x, y + 0.3, 0, w - 0.8, d * 0.75, h * 0.95, MORTAR, taper=max(0.06, 1 - taper))
        k.strata("Gorge rough course", x, y, 0, w, d, h, ROUGH, "7C756C", "8E877C", course=5.8, seed=seed,
                 taper=taper, retreat=0.16, block=6.0)


# ── BulwarkTalus: siege rubble and a fallen merlon ──────────────────────────
def _talus():
    k = _kit()
    k.obox("Fallen merlon", (-1.0, -0.4, 1.25), 3.3, 2.8, 3.4, STONE[1], yaw=18, tilt=-62, top=STONE[3])
    k.obox("Split ashlar", (1.9, -0.6, 0), 3.0, 2.2, 1.9, STONE[2], yaw=-11, top=CAP)
    k.obox("Split ashlar", (2.5, 1.4, 0), 2.0, 1.8, 1.2, ROUGH[0], yaw=33)
    k.obox("Split ashlar", (-2.9, -1.3, 0), 1.6, 1.4, 1.0, ROUGH[2], yaw=-25)
    k.obox("Split ashlar", (0.6, 1.9, 1.9), 1.8, 1.4, 0.9, STONE[3], yaw=8, tilt=14)
    k.obox("Split ashlar", (-0.4, -2.1, 0), 1.2, 1.0, 0.7, ROUGH[1], yaw=40)


# ── BulwarkTower: buttress tower carrying an iron brazier ───────────────────
def _tower():
    k = _kit()
    k.box("Battered plinth stone", 0, 0, 0, 12.4, 12.4, 3.2, ROUGH[1], top=ROUGH[2], bevel=0.12, taper=0.9)
    z = 3.2
    for i in range(8):
        h = 3.35
        k.box("Tower stone course", 0, 0, z, 9.0, 9.0, h - 0.12, STONE[i % 4], bevel=0.06)
        # Alternating long and short quoins lock the corners.
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            long_x = (i + (sx * sy > 0)) % 2
            k.box("Quoin stone", sx * (4.55 - (0.9 if long_x else 0.55)), sy * (4.55 - (0.55 if long_x else 0.9)),
                  z, 1.8 if long_x else 1.1, 1.1 if long_x else 1.8, h - 0.12, CAP, bevel=0.05)
        z += h
    for side in (-1, 1):
        # Stepped buttresses brace the two front corners.
        for j, (bh, bd, by) in enumerate(((14.0, 3.4, -5.6), (9.0, 2.6, -7.4), (4.6, 2.0, -8.8))):
            k.box("Buttress stone", side * 3.4, by + 0.3, 3.2, 2.4, bd, bh, STONE[(j + 1) % 4],
                  top=CAP, bevel=0.1, taper=1.0, dy=0.6)
    for zz in (11.5, 20.0):
        slit(0, -4.62, zz, 3.0)
    for zz, w in ((29.9, 10.4), (31.0, 11.0)):
        k.box("Corbel stone", 0, 0, zz, w, w, 1.1, STONE[2], top=CAP, bevel=0.08)
    for sx in (-1, 1):
        for sy in (-1, 1):
            k.box("Merlon stone", sx * 4.1, sy * 4.1, 32.1, 2.6, 2.6, 2.6, STONE[(sx + sy) % 4], top=CAP_TOP,
                  bevel=0.08)
        for sy in (-1, 1):
            k.box("Merlon stone", 0, sy * 4.95, 32.1, 2.4, 0.9, 2.0, STONE[1], top=CAP_TOP, bevel=0.06)
            k.box("Merlon stone", sy * 4.95, 0, 32.1, 0.9, 2.4, 2.0, STONE[3], top=CAP_TOP, bevel=0.06)
    k.prism("Iron brazier stem", 0, 0, 32.1, 1.4, 0.7, IRON)
    x, y, ztop, r = TOWER_BRAZIER
    k.prism("Iron brazier bowl", x, y, 33.5, ztop - 33.5, r * 0.75, IRON_HI, top_r=r + 0.3, sides=10, top=IRON_DK)
    k.prism("Ember bed", x, y, ztop - 0.02, 0.1, r, EMBER, sides=10)
    for a in range(4):
        ang = a * math.tau / 4 + math.pi / 4
        k.strut("Iron brazier leg", (0.5 * math.cos(ang), 0.5 * math.sin(ang), 32.1),
                ((r + 0.2) * math.cos(ang), (r + 0.2) * math.sin(ang), ztop - 0.3), 0.26, 0.26, IRON)
    k.strut("Iron banner arm", (0, -4.5, 27.6), (0, -6.8, 27.6), 0.35, 0.35, IRON)


# ── BulwarkBanner: navy banner with amber trim on an iron bracket ───────────
def _banner():
    k = _kit()
    cloth = [(-2.2, 1.0), (0.0, 2.7), (2.2, 1.0), (2.2, 11.2), (-2.2, 11.2)]
    trim = [(-2.55, 0.45), (0.0, 2.25), (2.55, 0.45), (2.55, 11.4), (-2.55, 11.4)]
    k.plate("Amber trim cloth", trim, 0.0, 0.16, AMBER_DK)
    k.plate("Banner cloth", cloth, -0.16, 0.0, NAVY, back=NAVY_DK)
    k.plate("Amber band cloth", [(-2.2, 9.2), (2.2, 9.2), (2.2, 9.9), (-2.2, 9.9)], -0.24, -0.16, AMBER)
    crest = [(-1.25, 8.2), (-1.25, 6.0), (-0.85, 4.95), (0.0, 4.3), (0.85, 4.95), (1.25, 6.0), (1.25, 8.2)]
    k.plate("Amber emblem cloth", crest, -0.26, -0.16, AMBER)
    tower = [(-0.6, 5.2), (0.6, 5.2), (0.6, 6.9), (0.85, 6.9), (0.85, 7.6), (-0.85, 7.6), (-0.85, 6.9),
             (-0.6, 6.9)]
    k.plate("Banner cloth", tower, -0.32, -0.26, NAVY_DK)
    k.strut("Iron banner pole", (-3.0, 0.05, 11.75), (3.0, 0.05, 11.75), 0.38, 0.38, IRON)
    for side in (-1, 1):
        k.prism("Iron pole finial", side * 3.2, 0.05, 11.45, 0.6, 0.32, IRON_HI)
        k.strut("Iron wall bracket", (side * 2.4, 0.05, 11.75), (side * 2.4, 1.3, 12.6), 0.24, 0.24, IRON)
        k.strut("Iron wall bracket", (side * 2.4, 1.3, 12.6), (side * 2.4, 1.3, 10.4), 0.24, 0.24, IRON)


# ── BulwarkViaduct: one arched span of the distant viaduct ──────────────────
def _viaduct():
    k = _kit()
    # One full pier in the middle and half piers at both ends, so spans tile along X.
    for x, w in ((0.0, 7.0), (-22.25, 3.5), (22.25, 3.5)):
        k.box("Viaduct cutwater stone", x, 0, 0, w + 1.6, 11.6, 6.0, HAZE[2], top=CAP, bevel=0.12, taper=0.94)
        z = 6.0
        for i in range(6):
            k.box("Viaduct pier stone", x, 0, z, w, 10.0, 3.8, HAZE[i % 3], bevel=0.06)
            z += 3.8
    for centre in (-12.25, 12.25):
        radius, spring = 7.75, 28.8
        steps = 7
        for i in range(steps):
            a0 = math.pi * i / steps
            a1 = math.pi * (i + 1) / steps
            p = (centre - radius * math.cos(a0), 0, spring + radius * math.sin(a0))
            q = (centre - radius * math.cos(a1), 0, spring + radius * math.sin(a1))
            k.strut("Viaduct voussoir stone", p, q, 10.2, 1.9, CAP if i % 2 else HAZE[1])
        for x, w, z0 in ((centre - 6.6, 2.8, 29.2), (centre + 6.6, 2.8, 29.2), (centre - 4.4, 2.2, 33.2),
                         (centre + 4.4, 2.2, 33.2)):
            k.box("Viaduct spandrel stone", x, 0, z0, w, 9.6, 38.6 - z0, HAZE[2])
        k.box("Viaduct spandrel stone", centre, 0, 37.3, 3.8, 9.6, 1.3, HAZE[0])
    k.box("Viaduct string stone", 0, 0, 38.6, 48.0, 10.8, 0.9, CAP, top=CAP_TOP)
    for side in (-1, 1):
        k.box("Viaduct parapet stone", 0, side * 4.6, 39.5, 48.0, 1.2, 2.2, HAZE[0], top=CAP)
        merlons("Viaduct merlon stone", -24, 24, side * 4.6, 41.7, 1.2, height=1.8, width=2.8, gap=2.4,
                palette=HAZE)


# ── BulwarkKeep: the twin-drum gatehouse keep ───────────────────────────────
def _drum(cx, top):
    k = _kit()
    k.prism("Drum battered stone", cx, 0, 0, 4.2, 8.0, ROUGH[1], top_r=7.2, sides=12, top=CAP)
    z = 4.2
    i = 0
    while z < top - 0.1:
        h = min(3.9, top - z)
        k.prism("Drum stone course", cx, 0, z, h - 0.12, 6.9 - (0.12 if i % 2 else 0), STONE[i % 4], sides=12)
        z += h
        i += 1
    k.prism("Drum corbel stone", cx, 0, top, 1.2, 7.7, STONE[2], sides=12, top=CAP)
    for j in range(12):
        a = j * math.tau / 12 + math.pi / 12
        if j % 2:
            k.strut("Drum merlon stone", (cx + 6.6 * math.cos(a), 6.6 * math.sin(a), top + 2.4),
                    (cx + 7.7 * math.cos(a), 7.7 * math.sin(a), top + 2.4), 2.7, 2.4, STONE[j % 4])
    for zz in (12.0, 22.0, 32.0):
        slit(cx, -6.92, zz, 3.0, 0.8)


def _keep():
    k = _kit()
    drum_top = 41.5
    for side in (-1, 1):
        _drum(side * 13.0, drum_top)
    ashlar("Gatehouse ashlar", 0, 0, 0, 18.4, 13.0, 30.0, STONE, unit=(6.1, 5.0), seed=7)
    k.box("Gatehouse corbel stone", 0, 0, 30.0, 19.2, 13.8, 1.2, STONE[2], top=CAP, bevel=0.08)
    merlons("Gatehouse merlon stone", -9.6, 9.6, -6.4, 31.2, 1.6, height=2.6, width=3.0, gap=1.9)
    merlons("Gatehouse merlon stone", -9.6, 9.6, 6.4, 31.2, 1.6, height=2.6, width=3.0, gap=1.9)
    # A closed gate: dark arch, iron portcullis, machicolation and twin banners.
    arch = [(-4.6, 0.2), (4.6, 0.2), (4.6, 9.0), (3.6, 11.6), (1.8, 12.9), (0.0, 13.3), (-1.8, 12.9),
            (-3.6, 11.6), (-4.6, 9.0)]
    k.plate("Gate arch stone", [(x * 1.3, z * 1.12) for x, z in arch], -6.85, -6.5, CAP)
    k.plate("Gate recess", arch, -6.95, -6.6, SLIT)
    for i in range(7):
        x = -3.9 + i * 1.3
        k.box("Iron portcullis bar", x, -7.1, 0.2, 0.42, 0.3, 11.9 - abs(x) * 0.35, IRON)
    for z in (2.6, 6.0, 9.4):
        k.box("Iron portcullis rail", 0, -7.18, z, 8.8, 0.26, 0.42, IRON_DK)
    for x in (-6.6, -3.3, 0.0, 3.3, 6.6):
        k.box("Machicolation corbel stone", x, -7.0, 26.6, 1.3, 1.4, 2.0, STONE[1], bevel=0.06)
    k.box("Machicolation stone", 0, -7.2, 28.6, 18.0, 1.6, 1.4, STONE[3], top=CAP, bevel=0.08)
    for side in (-1, 1):
        cloth = [(-2.0, 0.9), (0.0, 2.4), (2.0, 0.9), (2.0, 10.0), (-2.0, 10.0)]
        k.oplate("Banner cloth", cloth, -0.1, 0.06, NAVY, origin=(side * 6.2, -6.75, 13.6))
        k.oplate("Amber trim cloth", [(-2.3, 0.4), (0.0, 2.0), (2.3, 0.4), (2.3, 10.2), (-2.3, 10.2)],
                 0.06, 0.16, AMBER_DK, origin=(side * 6.2, -6.75, 13.6))
        k.oplate("Amber emblem cloth", [(-0.9, 7.6), (-0.9, 5.4), (0.0, 4.5), (0.9, 5.4), (0.9, 7.6)],
                 -0.18, -0.1, AMBER, origin=(side * 6.2, -6.75, 13.6))
        slit(side * 6.2, -6.6, 6.0, 2.6)
    # Brazier on the east drum, flagstaff with a pennant on the west.
    x, y, ztop, r = KEEP_BRAZIER
    k.prism("Iron brazier stem", x, y, drum_top + 1.2, 1.6, 0.8, IRON)
    k.prism("Iron brazier bowl", x, y, drum_top + 2.8, ztop - drum_top - 2.8, r * 0.75, IRON_HI, top_r=r + 0.35,
            sides=10, top=IRON_DK)
    k.prism("Ember bed", x, y, ztop - 0.02, 0.1, r, EMBER, sides=10)
    k.prism("Iron flagstaff", -13.0, 0, drum_top + 1.2, 13.0, 0.3, IRON, top_r=0.2)
    k.oplate("Banner cloth", [(0.0, 0.0), (7.2, 1.6), (0.0, 3.4)], -0.08, 0.08, NAVY, origin=(-12.75, 0, 51.4))
    k.oplate("Amber band cloth", [(0.0, 1.35), (5.2, 1.55), (5.2, 1.95), (0.0, 2.05)], -0.12, -0.08, AMBER,
             origin=(-12.75, 0, 51.4))


# ── BulwarkGate: the portcullis forward arch ────────────────────────────────
def _gate():
    k = _kit()
    half = GATE_OPENING / 2
    top = GATE_HEIGHT - 10.5
    for side in (-1, 1):
        cx = side * (half + 4.5)
        k.box("Foundation stone", side * (half + 4.65), 0, 0, 9.3, 9.0, 2.3, ROUGH[1], top=ROUGH[2], bevel=0.1)
        k.box("Plinth stone", cx, 0, 2.3, 9.0, 8.5, 1.5, STONE[2], top=CAP, bevel=0.1)
        k.box("Mortar core", cx, 0, 3.8, 8.5, 7.7, top - 3.8, MORTAR)
        rows = 9
        ch = (top - 3.8) / rows
        for i in range(rows):
            z0 = 3.8 + i * ch
            # Long and short jamb stones alternate at the opening and the outer arris.
            inner_w = 3.6 if i % 2 else 2.4
            k.box("Jamb quoin stone", side * (half + inner_w / 2 + 0.05), 0, z0 + 0.06, inner_w - 0.12, 8.04,
                  ch - 0.12, CAP if i % 2 else STONE[3], bevel=0.08)
            k.box("Jamb stone", side * (half + inner_w + (8.9 - inner_w) / 2), 0, z0 + 0.06,
                  8.9 - inner_w - 0.16, 7.94, ch - 0.12, STONE[i % 3], bevel=0.08)
        for face in (-1, 1):
            for h in (6.5, 13.5, 20.5):
                x = side * (half + (3.55 if h == 13.5 else 2.30))
                k.box("Register socket", x, face * 4.07, h - 0.96, 1.92, 0.16, 1.92, IRON_DK)
        k.box("Shoulder stone", side * (half + 5.1), 0, top, 10.2, 8.34, 1.05, STONE[2])
        k.box("Corbel stone", side * (half + 5.65), 0, top + 1.05, 11.3, 8.65, 1.45, STONE[0], top=CAP)
        # Navy banners hang high on the pier faces, clear of the register lights.
        cloth = [(-2.0, 0.9), (0.0, 2.6), (2.0, 0.9), (2.0, 15.6), (-2.0, 15.6)]
        trim = [(-2.35, 0.35), (0.0, 2.15), (2.35, 0.35), (2.35, 15.8), (-2.35, 15.8)]
        k.plate("Amber trim cloth", [(cx + x, 26.0 + z) for x, z in trim], -4.36, -4.2, AMBER_DK)
        k.plate("Banner cloth", [(cx + x, 26.0 + z) for x, z in cloth], -4.5, -4.36, NAVY)
        k.plate("Amber emblem cloth", [(cx + x, 26.0 + z) for x, z in
                                       [(-1.1, 12.6), (-1.1, 10.4), (0.0, 9.4), (1.1, 10.4), (1.1, 12.6)]],
                -4.58, -4.5, AMBER)
    bottom = GATE_HEIGHT - 8
    k.box("Lintel soffit stone", 0, 0, bottom, 2 * (half + 10.2), 7.25, 1.12, MORTAR)
    width = 2 * (half + 10.85)
    k.box("Mortar core", 0, 0, bottom + 1.12, width - 0.2, 7.6, 5.98, MORTAR)
    cuts = (0, 0.12, 0.25, 0.38, 0.5, 0.62, 0.75, 0.88, 1)
    for i, (a, b) in enumerate(zip(cuts, cuts[1:])):
        k.box("Lintel voussoir stone", (a + b - 1) * width / 2, 0, bottom + 1.12, (b - a) * width - 0.14, 8.12,
              5.98, (STONE[3], CAP, STONE[0], STONE[1])[i % 4], bevel=0.08)
    k.box("Cap stone", 0, 0, GATE_HEIGHT - 0.9, 2 * (half + 11.4), 8.68, 0.9, STONE[2], top=CAP)
    for face in (-1, 1):
        k.box("Sign mounting stone", 0, face * 4.11, GATE_HEIGHT - 6.23, 20, 0.17, 4.02, IRON_DK)
    merlons("Crest merlon stone", -(half + 11.0), -10.4, -2.4, GATE_HEIGHT, 3.6, height=3.0, width=3.0, gap=1.8)
    merlons("Crest merlon stone", 10.4, half + 11.0, -2.4, GATE_HEIGHT, 3.6, height=3.0, width=3.0, gap=1.8)
    k.box("Crest stone", 0, -1.0, GATE_HEIGHT, 20.0, 4.4, 4.2, STONE[1], top=CAP, bevel=0.1)
    k.box("Crest stone", 0, -1.0, GATE_HEIGHT + 4.2, 12.0, 3.6, 2.4, STONE[3], top=CAP_TOP, bevel=0.1)
    shield = [(-2.0, 4.4), (-2.0, 2.4), (-1.3, 1.0), (0.0, 0.3), (1.3, 1.0), (2.0, 2.4), (2.0, 4.4)]
    k.plate("Amber crest emblem", [(x, GATE_HEIGHT + z) for x, z in shield], -3.45, -3.15, AMBER_DK)
    k.plate("Navy crest field", [(x * 0.72, GATE_HEIGHT + 0.6 + z * 0.78) for x, z in shield], -3.6, -3.45, NAVY)
    # The raised portcullis: iron bars hang just under the soffit, clear of the walkway.
    for i in range(13):
        x = -half + 1.0 + i * (GATE_OPENING - 2.0) / 12
        k.box("Iron portcullis bar", x, 0, bottom - 6.4, 0.5, 0.5, 6.4, IRON)
        k.prism("Iron portcullis spike", x, 0, bottom - 7.3, 0.9, 0.08, IRON_HI, sides=4, top_r=0.32, rot=0)
    for z in (bottom - 5.6, bottom - 2.8, bottom - 0.5):
        k.box("Iron portcullis rail", 0, 0, z, GATE_OPENING - 1.0, 0.62, 0.45, IRON_DK)
    for side in (-1, 1):
        # Corbelled bartizans at the ends of the lintel.
        x = side * (half + 8.6)
        k.prism("Bartizan corbel stone", x, -1.0, GATE_HEIGHT - 3.2, 3.2, 1.6, STONE[2], sides=8, top_r=3.0)
        k.prism("Bartizan stone", x, -1.0, GATE_HEIGHT, 6.8, 3.0, STONE[1], sides=8, top=CAP)
        for j in range(8):
            if j % 2 == 0:
                a = j * math.tau / 8 + math.pi / 8
                k.strut("Bartizan merlon stone", (x + 2.3 * math.cos(a), -1.0 + 2.3 * math.sin(a), GATE_HEIGHT + 7.8),
                        (x + 3.1 * math.cos(a), -1.0 + 3.1 * math.sin(a), GATE_HEIGHT + 7.8), 1.6, 2.0, STONE[0])
        slit(x, -4.0, GATE_HEIGHT + 2.6, 2.2, 0.6)


# ── BulwarkShieldRack: timber rack of tower shields and pikes ───────────────
def _rack():
    k = _kit()
    half = SHIELD_RACK_WIDTH / 2
    for side in (-1, 1):
        k.strut("Timber rack leg", (side * half, -0.9, 0), (side * half, 0.3, 5.4), 0.45, 0.45, TIMBER_DK)
        k.strut("Timber rack leg", (side * half, 1.5, 0), (side * half, 0.3, 5.4), 0.45, 0.45, TIMBER_DK)
    k.strut("Timber rack rail", (-half - 0.3, 0.3, 5.3), (half + 0.3, 0.3, 5.3), 0.4, 0.5, TIMBER)
    k.strut("Timber rack rail", (-half, -0.55, 1.2), (half, -0.55, 1.2), 0.35, 0.4, TIMBER)
    outline = [(-1.2, 0.0), (1.2, 0.0), (1.2, 4.0), (0.85, 4.6), (-0.85, 4.6), (-1.2, 4.0)]
    for i, x in enumerate((-2.4, 0.0, 2.4)):
        face = (NAVY, "6F6A66", NAVY)[i]
        origin = (x, -0.75, 0.15)
        k.oplate("Iron shield rim", [(a * 1.12, b * 1.05 - 0.1) for a, b in outline], 0.0, 0.25, IRON_HI, origin,
                 tilt=12 + i * 3)
        k.oplate("Shield enamel", outline, -0.2, 0.0, face, origin, tilt=12 + i * 3)
        k.oplate("Amber shield chevron", [(-1.0, 2.0), (0.0, 3.0), (1.0, 2.0), (1.0, 2.6), (0.0, 3.6), (-1.0, 2.6)],
                 -0.3, -0.2, AMBER_DK, origin, tilt=12 + i * 3)
    for x in (-3.3, 3.3):
        k.strut("Pike timber shaft", (x, -0.2, 0), (x * 0.92, 0.6, 7.6), 0.22, 0.22, TIMBER)
        k.strut("Iron pike head", (x * 0.92, 0.6, 7.6), (x * 0.91, 0.66, 8.6), 0.36, 0.14, IRON_HI, 0.04, 0.04)


# ── BulwarkBrazier: iron brazier on a coursed plinth ────────────────────────
def _brazier():
    k = _kit()
    k.box("Plinth stone", 0, 0, 0, 3.4, 3.4, 1.2, ROUGH[1], top=STONE[2], bevel=0.1)
    k.box("Plinth stone", 0, 0, 1.2, 2.8, 2.8, 1.4, STONE[0], top=CAP, bevel=0.1)
    x, y, ztop, r = BRAZIER_COALS
    for a in range(3):
        ang = a * math.tau / 3 + 0.3
        k.strut("Iron brazier leg", (0.9 * math.cos(ang), 0.9 * math.sin(ang), 2.6),
                (1.3 * math.cos(ang), 1.3 * math.sin(ang), ztop - 0.2), 0.24, 0.24, IRON)
    k.prism("Iron brazier bowl", x, y, 3.4, ztop - 3.4, r * 0.6, IRON_HI, top_r=r + 0.3, sides=10, top=IRON_DK)
    k.prism("Ember bed", x, y, ztop - 0.02, 0.1, r, EMBER, sides=10)


# ── BulwarkPier: buttress pier of the round bastion court ───────────────────
def _pier():
    k = _kit()
    k.box("Pier plinth stone", 0, 0.4, 0, 7.6, 8.4, 1.6, ROUGH[1], top=ROUGH[2], bevel=0.12)
    z = 1.6
    for i in range(5):
        k.box("Pier stone course", 0, 0, z, 6.0, 6.0, 3.3 - 0.12, STONE[i % 4], bevel=0.06)
        z += 3.3
    for j, (h, d, y) in enumerate(((13.0, 3.0, 4.2), (8.4, 2.4, 6.4), (4.2, 1.8, 8.0))):
        k.box("Buttress stone", 0, y, 1.6, 4.4 - j * 0.6, d, h, STONE[(j + 2) % 4], top=CAP, bevel=0.1, dy=-0.4)
    k.box("Pier corbel stone", 0, 0, z, 6.8, 6.8, 0.9, STONE[2], top=CAP, bevel=0.08)
    k.prism("Pier cap stone", 0, 0, z + 0.9, 2.4, 3.4, STONE[1], sides=4, top_r=0.5, rot=math.pi / 4, top=CAP_TOP)
    # An iron sconce on the court face holds a small amber fire.
    x, y, ztop, r = PIER_SCONCE
    k.strut("Iron sconce bracket", (0, -3.0, ztop - 2.6), (0, y, ztop - 0.9), 0.3, 0.3, IRON)
    k.prism("Iron sconce cup", x, y, ztop - 1.1, 1.1, r * 0.55, IRON_HI, top_r=r + 0.2, sides=8, top=IRON_DK)
    k.prism("Ember bed", x, y, ztop - 0.02, 0.1, r, EMBER, sides=8)
    shield = [(-1.4, 3.0), (-1.4, 1.6), (-0.9, 0.6), (0.0, 0.0), (0.9, 0.6), (1.4, 1.6), (1.4, 3.0)]
    k.plate("Navy shield enamel", [(a, 7.0 + b) for a, b in shield], -3.25, -3.0, NAVY)
    k.plate("Amber shield chevron", [(-1.0, 8.6), (0.0, 9.5), (1.0, 8.6), (1.0, 9.1), (0.0, 10.0), (-1.0, 9.1)],
            -3.35, -3.25, AMBER_DK)


# ── BulwarkStandard: a freestanding rally banner for the open causeway ──────
def _standard():
    k = _kit()
    k.box("Plinth stone", 0, 0, 0, 4.4, 4.4, 1.2, ROUGH[1], top=ROUGH[2], bevel=0.1)
    k.box("Plinth stone", 0, 0, 1.2, 3.4, 3.4, 1.0, STONE[0], top=CAP, bevel=0.1)
    k.box("Plinth stone", 0, 0, 2.2, 2.4, 2.4, 0.6, STONE[3], top=CAP_TOP, bevel=0.08)
    k.prism("Iron standard pole", 0, 0, 2.8, 14.6, 0.3, IRON, top_r=0.24)
    k.strut("Iron standard crossbar", (-2.8, -0.35, 16.6), (2.8, -0.35, 16.6), 0.34, 0.34, IRON)
    k.prism("Iron standard finial", 0, 0, 17.4, 1.6, 0.34, IRON_HI, top_r=0.05, sides=4, rot=0)
    for side in (-1, 1):
        k.prism("Iron crossbar knob", side * 2.95, -0.35, 16.35, 0.5, 0.26, IRON_HI)
    cloth = [(-2.3, 6.8), (0.0, 8.6), (2.3, 6.8), (2.3, 16.4), (-2.3, 16.4)]
    trim = [(-2.65, 6.2), (0.0, 8.15), (2.65, 6.2), (2.65, 16.55), (-2.65, 16.55)]
    k.plate("Amber trim cloth", trim, -0.42, -0.3, AMBER_DK)
    k.plate("Banner cloth", cloth, -0.56, -0.42, NAVY, back=NAVY_DK)
    k.plate("Amber band cloth", [(-2.3, 14.6), (2.3, 14.6), (2.3, 15.3), (-2.3, 15.3)], -0.62, -0.56, AMBER)
    crest = [(-1.25, 13.6), (-1.25, 11.4), (-0.85, 10.35), (0.0, 9.7), (0.85, 10.35), (1.25, 11.4), (1.25, 13.6)]
    k.plate("Amber emblem cloth", crest, -0.64, -0.56, AMBER)
    tower = [(-0.6, 10.6), (0.6, 10.6), (0.6, 12.3), (0.85, 12.3), (0.85, 13.0), (-0.85, 13.0), (-0.85, 12.3),
             (-0.6, 12.3)]
    k.plate("Banner cloth", tower, -0.7, -0.64, NAVY_DK)


# ── BulwarkBarricade: a timber cheval-de-frise left by the siege ────────────
def _barricade():
    k = _kit()
    k.strut("Timber barricade beam", (-4.2, 0, 1.25), (4.2, 0, 1.25), 0.8, 0.8, TIMBER_DK)
    for i in range(6):
        x = -3.5 + i * 1.4
        lean = 0.25 if i % 2 else -0.25
        k.strut("Timber stake", (x + lean, -1.7, 0.0), (x - lean, 1.9, 2.9), 0.36, 0.36, TIMBER, 0.06, 0.06)
        k.strut("Timber stake", (x - lean, 1.7, 0.0), (x + lean, -1.9, 2.9), 0.36, 0.36, TIMBER, 0.06, 0.06)
    for x in (-2.8, 2.8):
        k.strut("Iron barricade band", (x, 0, 1.25), (x + 0.3, 0, 1.25), 1.0, 1.0, IRON)


def build_assets(kit):
    for name, painter in (
        ("BulwarkWallRidge", _wall),
        ("BulwarkParapetRidge", _parapet),
        ("BulwarkGorgeRidge", _gorge),
        ("BulwarkTalus", _talus),
        ("BulwarkTower", _tower),
        ("BulwarkBanner", _banner),
        ("BulwarkViaduct", _viaduct),
        ("BulwarkKeep", _keep),
        ("BulwarkGate", _gate),
        ("BulwarkShieldRack", _rack),
        ("BulwarkBrazier", _brazier),
        ("BulwarkPier", _pier),
        ("BulwarkStandard", _standard),
        ("BulwarkBarricade", _barricade),
    ):
        kit.begin(name)
        painter()
        kit.finish()
