"""Cinder Works (World 1 zone 5) painted family `CinderPaint`: a geothermal foundry cut into basalt.

Blender coordinates are studs, Z up, with the display front toward -Y and a ground
pivot, as in blender_block_terrain.py. Battlements follow the 32 x 32 footprint
convention (Blender X along the cliff, -Y toward the path) so the escarpment path
can stack them. Export:

    blender -b --python-exit-code 1 --python tools/export_world_art.py -- CinderPaint

The module imports nothing from Blender at load time. tools/world_zones/cinder.py
imports the layout tables below (GLOW, FORGE_GATE) to place native Neon overlays
exactly on the painted heat seams, bands and fire mouths of each placed mesh.
"""

import math

# ── Palette ────────────────────────────────────────────────────────────────
BASALT = ("433E3F", "4C4647", "565050", "5F5858")
TOE = "48423F"
ASH = "6E6661"
ASH_LIGHT = "807772"
MAGMA = "FF8A3D"
HOT = "FFC04A"
CRUST = "B4552A"
IRON = "4A4544"
IRON_LIGHT = "6A625C"
RUST = "7E5236"
FIREBRICK = "6B3B2C"
FIREBRICK_LIGHT = "7E4733"
SLAG = "4E3329"
SLAG_LIGHT = "644135"
# Neon brightens its colour; these read as molten orange in Studio daylight (FF8A3D reads yellow).
NEON_MAGMA = "FF5A16"
NEON_HOT = "FF8A1C"

# The forward arch keeps the shared gate layout (28.8-stud opening, 9-stud piers,
# lintel soffit at height - 8) so the pier and lintel hulls in world_courts fit it.
FORGE_GATE = {"opening": 28.8, "height": 56.0}

# Native Neon overlays, per asset: (x, y, z_bottom, width, depth, height, color) boxes
# in Blender coordinates. Each painted seam is the same box; the overlay is inflated.
GLOW = {}


# ── Layout tables (pure Python) ────────────────────────────────────────────
# Columnar basalt rendered square: (x, y, width, depth, height, joint fraction).
COLUMNS = {
    "CinderBattlement": (
        (-13.9, 0.6, 4.4, 11.6, 27.5, 0.46),
        (-9.7, 1.4, 4.3, 10.2, 31.0, 0.58),
        (-5.6, 0.2, 4.2, 12.4, 24.2, 0.41),
        (-1.5, 1.9, 4.4, 9.6, 32.0, 0.63),
        (2.7, 0.9, 4.1, 11.2, 28.6, 0.52),
        (6.8, 1.6, 4.3, 10.4, 22.8, 0.44),
        (10.9, 0.4, 4.2, 12.0, 30.2, 0.57),
        (14.2, 1.2, 3.6, 10.8, 25.4, 0.49),
    ),
    "CinderSeamBattlement": (
        (-13.9, 1.0, 4.4, 10.8, 29.8, 0.55),
        (-9.7, 0.3, 4.3, 12.2, 25.6, 0.47),
        (-5.6, 1.6, 4.2, 10.0, 32.0, 0.61),
        (-1.5, 0.5, 4.4, 11.8, 27.2, 0.43),
        (2.7, 1.8, 4.1, 9.8, 30.6, 0.59),
        (6.8, 0.2, 4.3, 12.4, 26.4, 0.50),
        (10.9, 1.3, 4.2, 10.6, 31.4, 0.62),
        (14.2, 0.7, 3.6, 11.6, 23.8, 0.45),
    ),
}
TOES = {
    "CinderBattlement": ((-8.0, -5.6, 12.0, 3.2, 6.4), (8.6, -5.4, 10.2, 3.0, 4.2)),
    "CinderSeamBattlement": ((-5.5, -5.5, 11.0, 3.2, 5.2), (10.0, -5.6, 9.0, 3.0, 7.0)),
}
# Stepped magma fissures across the upper third of the seamed course: per fissure,
# (column index, seam height) pairs, joined by vertical risers at column edges.
FISSURES = (
    ((0, 19.6), (1, 21.4), (2, 23.9), (3, 22.6), (4, 25.4)),
    ((5, 20.6), (6, 23.2), (7, 21.0)),
)
SEAM_DEPTH, SEAM_PROUD, SEAM_HEIGHT = 0.3, 0.12, 0.62


def _front(column):
    return column[1] - column[3] / 2


def _seams():
    columns = COLUMNS["CinderSeamBattlement"]
    boxes = []
    for fissure in FISSURES:
        for k, (index, z) in enumerate(fissure):
            x, _, w, _, h, _ = columns[index]
            y = _front(columns[index]) - SEAM_PROUD + SEAM_DEPTH / 2
            boxes.append((x, y, z, w * 0.86, SEAM_DEPTH, SEAM_HEIGHT))
            if k + 1 < len(fissure):
                nxt = fissure[k + 1][1]
                low, high = min(z, nxt), max(z, nxt)
                edge = x + w * 0.43 - 0.37  # inset so riser and bar side faces never coincide
                boxes.append((edge, y, low, SEAM_HEIGHT, SEAM_DEPTH, high - low + SEAM_HEIGHT))
    return boxes


def _inflate(boxes, color, pad=0.035):
    return [(x, y, z - pad, w + 2 * pad, d + 2 * pad, h + 2 * pad, color) for x, y, z, w, d, h in boxes]


SEAMS = _seams()
GLOW["CinderSeamBattlement"] = _inflate(SEAMS, NEON_MAGMA)

# Lava fall behind the far ridges: three basalt tiers and a stepped molten channel.
FALL_TIERS = ((0, 1.5, 0, 16, 9, 18), (0.5, 2.5, 18, 13, 7, 14), (-0.5, 3.0, 32, 10, 6, 12))
FALL_FLOW = (
    (-0.5, 1.6, 44.0, 4.6, 3.4, 0.28),
    (-0.5, -0.12 + 0.15, 32.0, 4.0, 0.3, 12.2),
    (-0.2, -0.45, 32.0, 4.4, 1.1, 0.28),
    (-0.2, -1.12 + 0.15, 18.0, 4.5, 0.3, 14.25),
    (0.1, -2.0, 18.0, 4.8, 2.2, 0.28),
    (0.1, -3.12 + 0.15, 0.0, 5.2, 0.3, 18.25),
    (0.3, -4.4, 0.0, 7.4, 2.9, 0.28),
)
GLOW["CinderLavaFall"] = _inflate(FALL_FLOW, NEON_MAGMA)

# Banded pier: two molten collars on a square basalt shaft.
PIER_BANDS = ((0, 0, 8.4, 5.7, 5.7, 1.0), (0, 0, 17.2, 5.7, 5.7, 1.0))
GLOW["CinderBandedPier"] = _inflate(PIER_BANDS, NEON_MAGMA, 0.03)

# Vent housing: one glowing intake slit on the display face.
VENT_SLIT = ((0, -3.06, 1.35, 6.0, 0.22, 0.75),)
GLOW["CinderVentHousing"] = _inflate(VENT_SLIT, NEON_MAGMA, 0.03)

# Furnace stack landmark: fire mouth, four molten collars and the crown rim.
FURNACE_MOUTH = ((0, -6.1, 2.4, 6.0, 0.3, 4.2),)
FURNACE_COLLARS = tuple((0, 0, z, 8.0, 8.0, 1.0) for z in (25.5, 33.5, 41.5, 49.5))
FURNACE_RIM = ((0, 0, 59.2, 7.4, 7.4, 0.35),)
GLOW["CinderFurnaceStack"] = (
    _inflate(FURNACE_MOUTH, NEON_MAGMA, 0.03) + _inflate(FURNACE_COLLARS, NEON_MAGMA, 0.03) + _inflate(FURNACE_RIM, NEON_HOT, 0.03)
)

# Exhaust stack: three molten bands on an octagonal flue. A round Neon ring just
# encloses each octagonal band (eighth field "cylinder": vertical cylinder part).
EXHAUST_BANDS = (22.0, 38.0, 54.0)
GLOW["CinderExhaustStack"] = [
    (0, 0, z - 0.04, 2 * (3.87 - 0.18 * k) + 0.08, 2 * (3.87 - 0.18 * k) + 0.08, 1.18, NEON_MAGMA, "cylinder")
    for k, z in enumerate(EXHAUST_BANDS)
]

# Slag cart: two hot cracks on the cooled slag heap.
CART_CRACKS = ((-0.7, -0.2, 3.95, 2.2, 0.32, 0.18), (0.9, 0.35, 3.75, 0.32, 1.6, 0.18))
GLOW["CinderSlagCart"] = _inflate(CART_CRACKS, NEON_MAGMA, 0.03)


def _gate_fins():
    half = FORGE_GATE["opening"] / 2
    boxes = []
    for side in (-1, 1):
        cx = side * (half + 6.7)
        for face in (-1, 1):
            y = face * (4.02 + SEAM_PROUD - SEAM_DEPTH / 2)
            boxes.append((cx, y, 6.0, 0.9, SEAM_DEPTH, 35.8))
            for k in range(8):
                z = 7.2 + k * 4.4
                shift = side * (0.6 if k % 2 else -0.6)
                boxes.append((cx + shift, y, z, 3.3, SEAM_DEPTH, 0.95))
    for face in (-1, 1):
        y = face * (4.06 + SEAM_PROUD - SEAM_DEPTH / 2)
        for side in (-1, 1):
            # Stepped heat registers either side of the destination sign.
            boxes.append((side * 15.2, y, 49.9, 4.6, SEAM_DEPTH, 0.8))
            boxes.append((side * 19.1, y, 51.6, 4.0, SEAM_DEPTH, 0.8))
            boxes.append((side * 17.25, y, 49.9, 0.75, SEAM_DEPTH, 2.5))
    return boxes


GATE_FINS = _gate_fins()
CRUCIBLE_POOL = ((0, 0, 61.0, 6.2, 3.6, 0.3),)
GLOW["CinderForgeGate"] = _inflate(GATE_FINS, NEON_MAGMA) + _inflate(CRUCIBLE_POOL, NEON_HOT, 0.03)


# ── Geometry helpers (Blender only) ────────────────────────────────────────
def _cuboid(name, box, color, top=None):
    from blender_field_assets import _mesh

    x, y, z, w, d, h = box
    a, b = w / 2, d / 2
    v = [
        (x - a, y - b, z), (x + a, y - b, z), (x + a, y + b, z), (x - a, y + b, z),
        (x - a, y - b, z + h), (x + a, y - b, z + h), (x + a, y + b, z + h), (x - a, y + b, z + h),
    ]
    faces = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    paint = [color, top or color, color, color, color, color]
    return _mesh(name, v, faces, paint)


def _block(name, x, y, z, w, d, h, color, top=None, bevel=0.1):
    from blender_block_terrain import _block as bevelled

    return bevelled(name, x, y, z, w, d, h, color, top, bevel=bevel)


def _prism(name, x, y, z, r, h, color, top=None, sides=8, r_top=None, bevel=0.0):
    from blender_field_assets import _loft

    rt = r if r_top is None else r_top
    turn = math.pi / sides

    def ring(level, radius):
        return [(x + radius * math.cos(turn + k * math.tau / sides), y + radius * math.sin(turn + k * math.tau / sides), level)
                for k in range(sides)]

    if bevel:
        rings = [ring(z, r), ring(z + h - bevel, rt), ring(z + h, rt - bevel)]
        palette = [(color,), (top or color,)]
    else:
        rings = [ring(z, r), ring(z + h, rt)]
        palette = [(color,)]
    return _loft(name, rings, palette, top=top or color)


def _axle(name, first, last, radius, color, sides=8):
    from blender_field_assets import _path

    return _path(name, [first, last], [radius, radius], (color,), sides=sides, turn=math.pi / sides)


def _frustum(name, x, y, z, w0, d0, w1, d1, h, color, top=None):
    from blender_field_assets import _loft

    def ring(level, w, d):
        a, b = w / 2, d / 2
        return [(x - a, y - b, level), (x + a, y - b, level), (x + a, y + b, level), (x - a, y + b, level)]

    return _loft(name, [ring(z, w0, d0), ring(z + h, w1, d1)], [(color,)], top=top or color)


def _seam_boxes(name, boxes, color):
    for box in boxes:
        _cuboid(name, box, color)


# ── Assets ─────────────────────────────────────────────────────────────────
def _battlement(asset):
    for i, (x, y, w, d, h, joint) in enumerate(COLUMNS[asset]):
        cap = 0.85 + 0.1 * (i % 3)
        low = h * joint
        _block("Basalt column foot", x, y, 0, w, d, low, BASALT[i % 4], BASALT[(i + 1) % 4], bevel=0.06)
        # A recessed joint and a lighter upper drum read as square columnar basalt.
        _block("Basalt column drum", x, y + 0.05, low + 0.32, w - 0.18, d - 0.2, h - low - cap - 0.32,
               BASALT[(i + 2) % 4], bevel=0.08)
        _cuboid("Basalt column joint", (x, y + 0.1, low, w - 0.5, d - 0.5, 0.32), TOE)
        _block("Ash cap", x, y, h - cap, w + 0.12, d + 0.12, cap, ASH, ASH_LIGHT, bevel=0.07)
    for x, y, w, d, h in TOES[asset]:
        _block("Basalt toe", x, y, 0, w, d, h - 0.7, TOE, bevel=0.06)
        _block("Basalt toe cap", x, y, h - 0.7, w + 0.1, d + 0.1, 0.7, ASH, ASH_LIGHT, bevel=0.05)
    if asset == "CinderSeamBattlement":
        _seam_boxes("Magma seam", SEAMS, MAGMA)


def _lava_fall():
    for i, (x, y, z, w, d, h) in enumerate(FALL_TIERS):
        _block("Basalt tier", x, y, z, w, d, h - 0.8, BASALT[(i + 1) % 4], bevel=0.08)
        _block("Basalt tier cap", x, y, z + h - 0.8, w + 0.12, d + 0.12, 0.8, ASH, ASH_LIGHT, bevel=0.06)
    for k, (x, y, z, w, d, h) in enumerate(((-6.2, -3.2, 0, 3.2, 3.0, 9.0), (6.4, -2.6, 0, 3.0, 4.0, 13.5),
                                            (5.6, -0.4, 18, 2.6, 3.0, 6.2))):
        _block("Basalt spur", x, y, z, w, d, h, BASALT[k % 4], ASH, bevel=0.06)
    for box in FALL_FLOW:
        _cuboid("Molten flow", box, MAGMA, HOT)
    # Cooling crust banks either side of the channel.
    for x in (-3.0, 3.3):
        _cuboid("Crust bank", (x, -3.4, 0, 1.0, 1.4, 1.3), CRUST)


def _banded_pier():
    _block("Basalt plinth", 0, 0, 0, 7.2, 7.2, 1.6, TOE, ASH, bevel=0.08)
    _block("Basalt base course", 0, 0, 1.6, 6.3, 6.3, 1.2, BASALT[2], ASH, bevel=0.06)
    _block("Basalt shaft", 0, 0, 2.8, 5.0, 5.0, 5.6, BASALT[1], bevel=0.05)
    _block("Basalt shaft", 0, 0, 9.4, 5.0, 5.0, 7.8, BASALT[3], bevel=0.05)
    _block("Basalt shaft", 0, 0, 18.2, 5.0, 5.0, 4.0, BASALT[0], bevel=0.05)
    for x, y, z, w, d, h in PIER_BANDS:
        _block("Molten band", x, y, z, w, d, h, MAGMA, HOT, bevel=0.05)
    _block("Iron capital", 0, 0, 22.2, 6.5, 6.5, 1.3, IRON, IRON_LIGHT, bevel=0.07)
    _block("Ash crown", 0, 0, 23.5, 5.2, 5.2, 0.9, ASH, ASH_LIGHT, bevel=0.06)
    for sx in (-1, 1):
        for sy in (-1, 1):
            _cuboid("Iron corner strap", (sx * 2.42, sy * 2.42, 2.8, 0.42, 0.42, 19.4), IRON)


def _vent_housing():
    _block("Basalt housing", 0, 0, 0, 8.0, 6.0, 3.1, BASALT[1], ASH, bevel=0.08)
    _cuboid("Intake frame", (0, -2.98, 1.0, 6.8, 0.2, 1.45), IRON)
    for x, y, z, w, d, h in VENT_SLIT:
        _cuboid("Molten intake", (x, y, z, w, d, h), MAGMA)
    _block("Iron hood", 0, 0.2, 3.1, 7.0, 5.0, 1.0, IRON, IRON_LIGHT, bevel=0.06)
    for k in range(4):
        _cuboid("Hood grille", (-2.55 + k * 1.7, 0.2, 4.1, 0.7, 4.4, 0.35), IRON_LIGHT)
    _block("Square flue", 2.4, 1.9, 4.1, 1.9, 1.9, 2.8, IRON, RUST, bevel=0.05)
    _block("Flue lip", 2.4, 1.9, 6.9, 2.3, 2.3, 0.4, RUST, bevel=0.04)
    for sx in (-1, 1):
        _cuboid("Bolted side plate", (sx * 4.05, 0, 0.6, 0.18, 4.6, 1.8), IRON)


def _slag_cart():
    for y in (-1.3, 1.3):
        _cuboid("Iron rail", (0, y, 0.25, 9.0, 0.34, 0.3), IRON_LIGHT)
    for k in range(5):
        _cuboid("Basalt sleeper", (-3.6 + k * 1.8, 0, 0, 0.8, 3.8, 0.25), TOE)
    _cuboid("Iron chassis", (0, 0, 1.15, 5.2, 3.0, 0.7), IRON)
    for x in (-1.7, 1.7):
        for y in (-1.3, 1.3):
            _axle("Iron wheel", (x, y - 0.22, 1.12), (x, y + 0.22, 1.12), 0.6, IRON_LIGHT)
    _frustum("Rust tub", 0, 0, 1.85, 4.3, 2.7, 5.3, 3.5, 1.9, RUST, IRON)
    _cuboid("Tub rim", (0, -1.78, 3.65, 5.4, 0.22, 0.32), IRON_LIGHT)
    _cuboid("Tub rim", (0, 1.78, 3.65, 5.4, 0.22, 0.32), IRON_LIGHT)
    for x, y, z, w, d, h in ((-0.9, -0.3, 3.3, 2.6, 2.2, 0.62), (1.0, 0.25, 3.2, 2.4, 2.4, 0.52),
                             (0.1, 0.0, 3.6, 1.6, 1.4, 0.36)):
        _block("Cooled slag", x, y, z, w, d, h, SLAG, SLAG_LIGHT, bevel=0.05)
    _seam_boxes("Molten crack", CART_CRACKS, MAGMA)
    _cuboid("Tow hitch", (2.95, 0, 1.3, 0.8, 0.5, 0.4), IRON)


def _furnace_stack():
    # Firebox with corner buttresses and an iron-framed fire mouth.
    _block("Firebrick firebox", 0, 0, 0, 14.0, 12.0, 12.0, FIREBRICK, FIREBRICK_LIGHT, bevel=0.1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            _block("Basalt buttress", sx * 6.6, sy * 5.6, 0, 3.0, 3.0, 13.2, BASALT[(sx + sy) % 4], ASH, bevel=0.08)
    _cuboid("Iron mouth frame", (0, -6.02, 1.6, 8.2, 0.3, 6.0), IRON)
    for x, y, z, w, d, h in FURNACE_MOUTH:
        _cuboid("Fire mouth", (x, y, z, w, d, h), MAGMA, HOT)
    _cuboid("Mouth lintel", (0, -6.2, 7.6, 9.0, 0.6, 1.1), IRON_LIGHT)
    for sx in (-1, 1):
        _block("Coal hopper", sx * 9.6, 1.2, 0, 4.0, 6.0, 7.5, IRON, RUST, bevel=0.07)
        _frustum("Hopper chute", sx * 9.6, 1.2, 7.5, 4.0, 6.0, 5.0, 7.0, 2.2, RUST, IRON_LIGHT)
    # Stepped hood up to the square flue.
    _block("Basalt hood", 0, 0, 12.0, 12.4, 10.6, 4.0, BASALT[2], ASH, bevel=0.1)
    _block("Basalt hood", 0, 0, 16.0, 9.6, 9.0, 3.4, BASALT[1], ASH, bevel=0.1)
    z = 19.4
    tones = (BASALT[0], IRON, BASALT[3], IRON, BASALT[1])
    for k, collar in enumerate((25.5, 33.5, 41.5, 49.5, 58.0)):
        _block("Square flue course", 0, 0, z, 7.0, 7.0, collar - z, tones[k], bevel=0.06)
        if collar < 58:
            _block("Molten collar", 0, 0, collar, 7.92, 7.92, 1.0, MAGMA, HOT, bevel=0.05)
            z = collar + 1.0
        else:
            z = collar
    _block("Iron crown", 0, 0, 58.0, 9.4, 9.4, 1.4, IRON, IRON_LIGHT, bevel=0.08)
    _cuboid("Crown rim", FURNACE_RIM[0][:6], HOT)
    for sx in (-1, 1):
        _cuboid("Crown bracket", (sx * 3.8, 0, 55.6, 0.6, 6.0, 2.4), IRON_LIGHT)
    # Iron ladder on the flank facing the route.
    for k in range(10):
        _cuboid("Ladder rung", (3.72, -1.2, 20.5 + k * 3.6, 0.3, 1.6, 0.25), IRON_LIGHT)
    for y in (-1.95, -0.45):
        _cuboid("Ladder rail", (3.72, y, 19.5, 0.3, 0.25, 37.5), IRON)


def _exhaust_stack():
    _block("Basalt plinth", 0, 0, 0, 10.4, 10.4, 3.6, TOE, ASH, bevel=0.1)
    for a in range(4):
        dx, dy = ((1, 0), (0, 1), (-1, 0), (0, -1))[a]
        _block("Basalt fin", dx * 4.3, dy * 4.3, 3.6, 2.2 if dx else 1.2, 1.2 if dx else 2.2, 6.5, BASALT[2], ASH, bevel=0.05)
    z = 3.6
    for k, band in enumerate(EXHAUST_BANDS + (66.0,)):
        r = 3.75 - 0.18 * k
        _prism("Iron flue drum", 0, 0, z, r, band - z, (IRON, BASALT[1], IRON, BASALT[3])[k], r_top=r - 0.12)
        if band < 66:
            _prism("Molten band", 0, 0, band, r + 0.12, 1.1, MAGMA, HOT)
            z = band + 1.1
    _prism("Iron lip", 0, 0, 66.0, 3.5, 1.2, IRON_LIGHT, IRON, bevel=0.2)
    _prism("Soot throat", 0, 0, 67.0, 2.6, 0.25, TOE)
    for a in range(4):
        angle = math.radians(45 + 90 * a)
        _cuboid("Guy bracket", (3.5 * math.cos(angle), 3.5 * math.sin(angle), 44.0, 0.5, 0.5, 4.0), IRON_LIGHT)


def _forge_gate():
    half = FORGE_GATE["opening"] / 2
    height = FORGE_GATE["height"]
    top = height - 10.5
    for side in (-1, 1):
        cx = side * (half + 4.5)
        _block("Basalt foundation", side * (half + 4.65), 0, 0, 10.4, 9.4, 2.4, TOE, ASH, bevel=0.08)
        _block("Basalt pier", cx, 0, 2.4, 9.0, 8.04, 12.0, BASALT[1], bevel=0.06)
        _block("Basalt pier", cx, 0, 14.6, 9.0, 8.04, 16.4, BASALT[3], bevel=0.06)
        _block("Basalt pier", cx, 0, 31.0, 9.0, 8.04, top - 31.0, BASALT[0], bevel=0.06)
        for z in (14.1, 30.5):
            _cuboid("Iron strap", (cx, 0, z, 9.4, 8.5, 1.0), IRON)
        _block("Iron shoulder", side * (half + 5.1), 0, top, 10.2, 8.34, 1.05, IRON, IRON_LIGHT, bevel=0.05)
        _block("Basalt corbel", side * (half + 5.65), 0, top + 1.05, 11.3, 8.65, 1.45, BASALT[2], ASH, bevel=0.06)
        # Exhaust finials stand on the lintel ends.
        _block("Finial stack", side * 22.2, 0, height, 3.4, 3.4, 4.6, IRON, bevel=0.06)
        _block("Finial lip", side * 22.2, 0, height + 4.6, 4.0, 4.0, 0.7, IRON_LIGHT, MAGMA, bevel=0.05)
    bottom = height - 8
    _block("Iron soffit", 0, 0, bottom, 2 * (half + 10.2), 7.25, 1.12, IRON, bevel=0.04)
    width = 2 * (half + 10.85)
    cuts = (0, 0.18, 0.37, 0.63, 0.82, 1)
    for i, (a, b) in enumerate(zip(cuts, cuts[1:])):
        tone = (BASALT[2], IRON, BASALT[0], IRON, BASALT[2])[i]
        _block("Lintel block", (a + b - 1) * width / 2, 0, bottom + 1.12, (b - a) * width - 0.09, 8.12, 5.98, tone, bevel=0.06)
    _block("Ash cap slab", 0, 0, height - 0.9, 2 * (half + 11.4), 8.68, 0.9, ASH, ASH_LIGHT, bevel=0.06)
    for face in (-1, 1):
        _cuboid("Sign mount", (0, face * 4.11, height - 6.23, 20.0, 0.17, 4.02), IRON)
    _seam_boxes("Heat fin", GATE_FINS, MAGMA)
    # Crucible crest: a square-lipped ladle above the doorway.
    _frustum("Crucible body", 0, 0, height, 5.4, 3.0, 7.4, 4.6, 4.6, IRON, IRON_LIGHT)
    _cuboid("Crucible lip", (0, 0, height + 4.6, 7.8, 5.0, 0.4), IRON_LIGHT)
    _cuboid("Molten pool", CRUCIBLE_POOL[0][:6], HOT)
    for side in (-1, 1):
        _cuboid("Trunnion", (side * 4.1, 0, height + 2.4, 1.2, 1.2, 1.2), RUST)
        _cuboid("Cradle arm", (side * 5.0, 0, height, 0.7, 1.4, 3.0), IRON)


def _basalt_talus():
    for i, (x, y, z, w, d, h) in enumerate((
        (-1.1, 0.4, 0, 4.4, 3.8, 3.1), (2.3, -0.6, 0, 2.6, 2.4, 1.9),
        (-0.4, 0.9, 3.1, 2.6, 2.4, 1.6), (-3.4, -1.3, 0, 1.6, 1.5, 1.0), (1.1, 1.7, 0, 2.0, 1.8, 2.5),
    )):
        _block("Basalt talus block", x, y, z, w, d, h, BASALT[i % 4], ASH if i % 2 else ASH_LIGHT, bevel=0.08)


ASSETS = (
    ("CinderBattlement", lambda: _battlement("CinderBattlement")),
    ("CinderSeamBattlement", lambda: _battlement("CinderSeamBattlement")),
    ("CinderLavaFall", _lava_fall),
    ("CinderBandedPier", _banded_pier),
    ("CinderVentHousing", _vent_housing),
    ("CinderSlagCart", _slag_cart),
    ("CinderFurnaceStack", _furnace_stack),
    ("CinderExhaustStack", _exhaust_stack),
    ("CinderForgeGate", _forge_gate),
    ("CinderBasaltTalus", _basalt_talus),
)


def stud_tiling(kit, names):
    """Bake the named assets with the world-unit stud charts BlockTerrain uses.

    export_world_art.py tiles its "studs" finish (one moulded stud per stud, split at
    eight-stud charts) only for the BlockTerrain, BlockGates and BlockShops families.
    The late-zone families need the same surface on their cliffs, piers and gates to
    match zones 1-4, so this wraps the exporter's read_geometry for these asset names
    only. Other names, families and the exporter file are unchanged. Idempotent.
    """
    namespace = type(kit).__init__.__globals__
    current = namespace.get("read_geometry")
    if current is None:
        raise RuntimeError("stud_tiling expects export_world_art.AssetKit")
    names = set(names)
    if hasattr(current, "stud_tiled"):
        current.stud_tiled.update(names)
        return

    def read_geometry(name, objects, tiled=False):
        return current(name, objects, tiled or name in read_geometry.stud_tiled)

    read_geometry.stud_tiled = names
    namespace["read_geometry"] = read_geometry


def build_assets(kit):
    stud_tiling(kit, [name for name, _ in ASSETS])
    for name, build in ASSETS:
        kit.begin(name)
        build()
        kit.finish()
