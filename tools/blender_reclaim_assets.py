"""Reclamation Yard (World 1 zone 6) painted family `ReclaimPaint`: a chemical reclamation plant.

Same conventions as blender_cinder_assets.py: studs, Z up, display front toward -Y,
ground pivot, battlements on the 32 x 32 footprint. Export:

    blender -b --python-exit-code 1 --python tools/export_world_art.py -- ReclaimPaint

Architectural masses (walls, columns, sumps, the purge tower and the gate) bake
with world-unit studs like BlockTerrain. Round plant (tanks, pipes, drums, lamps
and the pipe gantry) keeps the exporter's metal and wood finishes.
tools/world_zones/reclaim.py imports GLOW and BARRIER_GATE for its Neon overlays.
"""

import math

from blender_cinder_assets import _axle, _block, _cuboid, _frustum, _inflate, _prism, stud_tiling

CONCRETE = ("6E716C", "777A74", "666963", "7F827B")
CONCRETE_CAP = "959891"
RUST = ("8A4E2E", "9C5A34", "7A4529", "A8653A")
STEEL = "3F4442"
STEEL_LIGHT = "5F6662"
GALV = "8C928C"
GALV_LIGHT = "A7ACA6"
GREEN = "8BEA52"
GREEN_DEEP = "4E8A36"
SLUDGE = "3F4A3A"
DRUM_BLUE = "56687A"
LAMP = "E6F5D2"
TIMBER = "8B6A48"
# Neon brightens its colour; these read as acid green in Studio daylight (8BEA52 reads yellow-green).
NEON_GREEN = "34D12A"
NEON_EFFLUENT = "2FB428"
NEON_LAMP = "D6F2C2"

BARRIER_GATE = {"opening": 28.8, "height": 56.0}
GLOW = {}
PROUD, DEPTH = 0.12, 0.3


def _on_front(face_y, x, z, w, h):
    """A glowing inlay standing PROUD in front of a -Y face at face_y."""
    return (x, face_y - PROUD + DEPTH / 2, z, w, DEPTH, h)


# ── Layout tables ──────────────────────────────────────────────────────────
WALL_BAYS = ((-12.05, 22.5), (-4.0, 26.5), (4.05, 20.6), (12.1, 24.4))
WALL_UPPER = ((-10.5, 4.6, 9.6, 5.0, 31.0), (0.5, 5.0, 10.4, 4.2, 28.0), (11.0, 4.4, 10.0, 5.4, 32.0))

STACK_TOWERS = ((-11.5, 0.2, 8.4, 9.0, 27.0), (-2.2, 2.0, 7.0, 7.6, 32.0), (9.8, 0.6, 9.6, 9.4, 24.5))
STACK_VENTS = (
    _on_front(2.0 - 3.8, -2.2, 26.4, 5.4, 0.85),
    _on_front(0.6 - 4.7, 9.8, 19.2, 7.2, 0.85),
    _on_front(0.2 - 4.5, -11.5, 21.4, 6.2, 0.85),
)
GLOW["ReclaimStackBattlement"] = _inflate(STACK_VENTS, NEON_GREEN)

TANK_R, TANK_H = 4.2, 12.5
TANK_FACE = -TANK_R * math.cos(math.pi / 12)
TANK_GAUGE = (_on_front(TANK_FACE - 0.1, 0, 5.0, 1.5, 6.0),)
GLOW["ReclaimFilterTank"] = _inflate(TANK_GAUGE, NEON_GREEN, 0.03)

SUMP_FLUID = ((0, 0, 0.25, 13.9, 6.9, 0.3),)  # inset from the sludge bed so no face coincides
GLOW["ReclaimSump"] = _inflate(SUMP_FLUID, NEON_EFFLUENT, 0.0)

PURGE_RINGS = tuple((0, 0, z, 8.2, 8.2, 0.7) for z in (19.0, 29.5, 40.0, 50.0))
PURGE_BEACON = ((0, 0, 61.4, 2.2, 2.2, 1.4),)
GLOW["ReclaimPurgeTower"] = _inflate(PURGE_RINGS, NEON_GREEN, 0.03) + _inflate(PURGE_BEACON, NEON_GREEN, 0.03)

COLUMN_BANDS = ((0, 0, 5.0, 5.7, 5.7, 1.0), (0, 0, 18.6, 5.7, 5.7, 1.0))
GLOW["ReclaimColumn"] = _inflate(COLUMN_BANDS, NEON_GREEN, 0.03)

LAMP_LENS = ((0, -2.8, 15.02, 1.1, 1.2, 0.16),)
GLOW["ReclaimLampPost"] = _inflate(LAMP_LENS, NEON_LAMP, 0.02)

GANTRY_SPAN = 224.0
GANTRY_PIPE = (0, -0.5, 23.0, 0.9)  # x, y, z of the axis and radius of the green process line
GLOW["ReclaimPipeGantry"] = [(0, -0.5, 23.0 - 0.95, GANTRY_SPAN + 2, 1.9, 1.9, NEON_GREEN, "xcylinder")]


def _gate_glow():
    half = BARRIER_GATE["opening"] / 2
    boxes = []
    for side in (-1, 1):
        # Barrier emitters on the inner faces, standing into the opening.
        boxes.append((side * (half - PROUD + DEPTH / 2), 0, 3.0, DEPTH, 2.6, 41.0))
        for face in (-1, 1):
            y = face * (4.02 + PROUD - DEPTH / 2)
            for k in range(6):
                boxes.append((side * (half + 6.6), y, 33.4 + k * 1.95, 3.4, DEPTH, 0.7))
    boxes.append(_on_front(-2.0, 0, BARRIER_GATE["height"] + 1.6, 3.2, 1.6))
    return boxes


GATE_GLOW = _gate_glow()
GLOW["ReclaimBarrierGate"] = _inflate(GATE_GLOW, NEON_GREEN)


# ── Assets ─────────────────────────────────────────────────────────────────
def _wall():
    _block("Concrete plinth", 0, 0.8, 0, 32.2, 12.6, 4.2, CONCRETE[0], CONCRETE_CAP, bevel=0.1)
    for k, (x, top) in enumerate(WALL_BAYS):
        _block("Steel backing", x, 2.2, 4.2, 7.9, 9.0, top - 4.2, STEEL, STEEL_LIGHT, bevel=0.06)
        _cuboid("Rust sheet", (x, -2.45, 4.7, 7.6, 0.3, top - 5.3), RUST[k % 4])
        for r in range(7):
            _cuboid("Rust rib", (x - 3.3 + r * 1.1, -2.72, 4.7, 0.45, 0.26, top - 5.3), RUST[(k + 1) % 4])
        _cuboid("Steel coping", (x, -1.95, top - 0.6, 8.1, 1.6, 0.6), STEEL_LIGHT)
        _cuboid("Steel kick rail", (x, -2.75, 4.2, 8.0, 0.55, 0.5), STEEL)
    for i, px in enumerate((-15.6, -8.02, 0.02, 8.07, 15.6)):
        neighbours = [top for x, top in WALL_BAYS if abs(x - px) < 9]
        _block("Steel post", px, -2.65, 4.2, 0.9, 1.1, max(neighbours) + 0.8 - 4.2, STEEL, STEEL_LIGHT, bevel=0.05)
    for x, y, w, d, h in WALL_UPPER:
        _block("Concrete upper block", x, y, 4.2, w, d, h - 5.2, CONCRETE[2], CONCRETE_CAP, bevel=0.08)
        _block("Rust roof", x, y, h - 1.0, w + 0.2, d + 0.2, 1.0, RUST[3], RUST[1], bevel=0.06)
        _cuboid("Steel window band", (x, y - d / 2 - 0.12, h - 5.2, w * 0.72, 0.3, 1.3), STEEL)
    _axle("Steel downpipe", (-8.02, -3.55, 4.25), (-8.02, -3.55, 25.0), 0.36, GALV)
    _cuboid("Downpipe shoe", (-8.02, -3.9, 4.2, 0.9, 1.0, 0.5), GALV_LIGHT)


def _stack_wall():
    _block("Concrete base", 0, 1.0, 0, 32.2, 12.0, 14.0, CONCRETE[2], CONCRETE_CAP, bevel=0.1)
    for i, (x, y, w, d, h) in enumerate(STACK_TOWERS):
        _block("Concrete tower", x, y, 0, w, d, h - 1.0, CONCRETE[i % 4], CONCRETE_CAP, bevel=0.08)
        _block("Rust roof", x, y, h - 1.0, w + 0.2, d + 0.2, 1.0, RUST[i % 4], RUST[(i + 2) % 4], bevel=0.06)
        front = y - d / 2
        for z in (h - 11.0, h - 16.0):
            _cuboid("Steel window band", (x, front - 0.1, z, w * 0.76, 0.3, 1.4), STEEL)
        _block("Roof unit", x - w * 0.18, y + 0.6, h, w * 0.34, d * 0.3, 1.6, STEEL_LIGHT, GALV, bevel=0.05)
    for box in STACK_VENTS:
        _cuboid("Green vent", box, GREEN)
    _prism("Steel silo", 4.0, 3.6, 0, 3.6, 29.0, GALV, sides=10)
    for k, (r, h) in enumerate(((3.0, 1.0), (2.1, 1.0), (1.1, 1.2))):
        _prism("Steel silo cap", 4.0, 3.6, 29.0 + k, r, h, (GALV_LIGHT, GALV, STEEL_LIGHT)[k], sides=10)
    _prism("Steel silo band", 4.0, 3.6, 18.0, 3.72, 0.7, STEEL, sides=10)
    _axle("Steel bridge pipe", (-7.3, -0.5, 22.6), (-5.7, -0.5, 22.6), 0.7, GALV)
    _axle("Steel bridge pipe", (1.3, 2.2, 21.2), (5.0, 2.2, 21.2), 0.6, RUST[0])


def _filter_tank():
    _block("Concrete stone plinth", 0, 0, 0, 10.4, 10.4, 1.2, CONCRETE[1], CONCRETE_CAP, bevel=0.08)
    for a in range(4):
        angle = math.radians(45 + 90 * a)
        _cuboid("Steel leg", (3.2 * math.cos(angle), 3.2 * math.sin(angle), 1.2, 0.8, 0.8, 2.0), STEEL)
    _prism("Steel tank shell", 0, 0, 3.0, TANK_R, TANK_H, GALV, sides=12)
    for z in (5.6, 12.4):
        _prism("Steel band", 0, 0, z, TANK_R + 0.14, 0.6, STEEL_LIGHT, sides=12)
    _prism("Steel dome", 0, 0, 15.5, TANK_R, 0.8, GALV_LIGHT, r_top=TANK_R - 1.1, sides=12)
    _prism("Steel dome", 0, 0, 16.3, TANK_R - 1.1, 0.6, GALV, r_top=TANK_R - 2.3, sides=12)
    _cuboid("Steel hatch", (0.6, 0.4, 16.9, 1.4, 1.4, 0.5), STEEL)
    _cuboid("Steel gauge frame", (0, TANK_FACE - 0.06, 4.6, 2.1, 0.22, 6.8), STEEL)
    for box in TANK_GAUGE:
        _cuboid("Green gauge", box, GREEN)
    _axle("Steel outlet", (2.1, TANK_FACE + 0.4, 4.1), (2.1, -6.0, 4.1), 0.5, GALV_LIGHT)
    _axle("Rust valve wheel", (2.1, -6.0, 4.1), (2.1, -6.3, 4.1), 0.95, RUST[0])
    _axle("Steel outlet", (2.1, -6.3, 4.1), (2.1, -6.3, 1.2), 0.45, GALV_LIGHT)
    for y in (-0.45, 0.45):
        _cuboid("Steel ladder rail", (TANK_R + 0.25, y, 3.0, 0.18, 0.18, 13.4), STEEL_LIGHT)
    for k in range(11):
        _cuboid("Steel ladder rung", (TANK_R + 0.25, 0, 3.8 + k * 1.15, 0.16, 0.9, 0.14), STEEL_LIGHT)


def _pipe_rack():
    for fx in (-11.0, 0.0, 11.0):
        for y in (-1.6, 1.6):
            _cuboid("Steel post", (fx, y, 0, 0.7, 0.7, 9.4), STEEL)
            _cuboid("Steel foot plate", (fx, y, 0, 1.3, 1.3, 0.25), STEEL_LIGHT)
        for z in (3.7, 7.9):
            _cuboid("Steel crossbeam", (fx, 0, z, 0.6, 4.0, 0.5), STEEL_LIGHT)
    for y, z, r, color in ((-0.9, 4.75, 0.55, GALV), (0.75, 4.85, 0.65, GREEN_DEEP), (0.0, 8.95, 0.55, RUST[1])):
        _axle("Steel process pipe", (-12.4, y, z), (12.4, y, z), r, color, sides=10)
        for fx in (-6.0, 5.5):
            _axle("Steel flange", (fx - 0.16, y, z), (fx + 0.16, y, z), r + 0.16, STEEL_LIGHT, sides=10)
    _axle("Steel valve stem", (3.0, 0.75, 5.5), (3.0, 0.75, 6.6), 0.16, STEEL)
    _axle("Rust valve wheel", (3.0, 0.75, 6.6), (3.0, 0.75, 6.8), 0.75, RUST[2])
    _cuboid("Steel bolted brace", (-5.5, 0, 7.9, 11.0, 0.35, 0.35), STEEL)


def _drum(x, y, z, color, lid):
    _prism("Steel drum shell", x, y, z, 0.95, 2.9, color, sides=12)
    for dz in (0.95, 1.95):
        _prism("Steel drum band", x, y, z + dz, 1.0, 0.16, STEEL_LIGHT, sides=12)
    _prism("Steel drum lid", x, y, z + 2.9, 0.88, 0.12, lid, sides=12)


def _drum_stack():
    _cuboid("Wood pallet base", (0, 0, 0, 6.2, 4.2, 0.2), TIMBER)
    for y in (-1.6, 0, 1.6):
        _cuboid("Wood pallet slat", (0, y, 0.2, 6.2, 0.8, 0.25), "9A7752")
    tones = (RUST[1], GREEN_DEEP, GALV, DRUM_BLUE, RUST[3])
    for i, (x, y) in enumerate(((-1.95, -0.95), (0.1, -1.05), (2.15, -0.75), (-0.95, 1.0), (1.15, 1.05))):
        _drum(x, y, 0.45, tones[i], GREEN_DEEP if i % 2 == 0 else GALV_LIGHT)
    _drum(0.1, 0.0, 3.35, RUST[0], GREEN_DEEP)
    _axle("Steel drum shell", (3.4, 2.7, 0.95), (6.3, 2.7, 0.95), 0.95, GREEN_DEEP, sides=12)
    for x in (4.35, 5.35):
        _axle("Steel drum band", (x - 0.08, 2.7, 0.95), (x + 0.08, 2.7, 0.95), 1.0, STEEL_LIGHT, sides=12)


def _sump():
    for box in ((0, -4.0, 0, 16.0, 1.0, 0.9), (0, 4.0, 0, 16.0, 1.0, 0.9),
                (-7.5, 0, 0, 1.0, 7.0, 0.9), (7.5, 0, 0, 1.0, 7.0, 0.9)):
        _block("Concrete curb", *box, CONCRETE[1], CONCRETE_CAP, bevel=0.06)
    _cuboid("Sludge bed", (0, 0, 0, 14.0, 7.0, 0.25), SLUDGE)
    for box in SUMP_FLUID:
        _cuboid("Green effluent", box, "6FD13F")
    _cuboid("Steel grate", (0, 4.0, 0.9, 15.6, 1.3, 0.16), STEEL_LIGHT)
    for k in range(8):
        _cuboid("Steel grate bar", (-6.6 + k * 1.9, 4.0, 1.06, 0.22, 1.3, 0.12), STEEL)
    for sx in (-1, 1):
        for sy in (-1, 1):
            _block("Steel bollard", sx * 7.5, sy * 4.0, 0.9, 0.8, 0.8, 1.4, STEEL, RUST[3], bevel=0.05)
    _axle("Steel drain", (4.6, 4.5, 0.62), (4.6, 6.2, 0.62), 0.45, GALV)
    _axle("Steel drain", (-3.0, 4.5, 0.62), (-3.0, 6.2, 0.62), 0.45, GALV)


def _purge_tower():
    _block("Concrete base", 0, 0, 0, 15.0, 15.0, 3.0, CONCRETE[0], CONCRETE_CAP, bevel=0.1)
    _block("Concrete base", 0, 0, 3.0, 12.0, 12.0, 3.4, CONCRETE[3], CONCRETE_CAP, bevel=0.1)
    _cuboid("Steel door", (0, -6.05, 3.0, 3.0, 0.2, 3.2), STEEL)
    z = 6.4
    tones = (CONCRETE[2], STEEL, CONCRETE[1], STEEL, CONCRETE[0])
    for k, ring in enumerate((19.0, 29.5, 40.0, 50.0, 56.0)):
        _block("Square core", 0, 0, z, 7.0, 7.0, ring - z, tones[k], bevel=0.06)
        if ring < 56.0:
            _block("Green vent ring", 0, 0, ring, 8.12, 8.12, 0.7, GREEN, bevel=0.04)
            z = ring + 0.7
    # Four filter housings cross the core, alternating direction.
    for k, zc in enumerate((14.0, 24.5, 35.0, 45.0)):
        along_x = k % 2 == 0
        a = (-6.4, 0, zc) if along_x else (0, -6.4, zc)
        b = (6.4, 0, zc) if along_x else (0, 6.4, zc)
        _axle("Green filter housing", a, b, 1.9, GREEN_DEEP, sides=8)
        for end in (-1, 1):
            p = (end * 6.6, 0, zc) if along_x else (0, end * 6.6, zc)
            q = (end * 7.0, 0, zc) if along_x else (0, end * 7.0, zc)
            _axle("Steel end cap", p, q, 2.2, STEEL_LIGHT, sides=8)
    # Catwalk ring with posts at mid height.
    _cuboid("Steel catwalk", (0, 0, 31.6, 11.4, 11.4, 0.4), STEEL_LIGHT)
    for sx in (-1, 1):
        for sy in (-1, 1):
            _cuboid("Steel rail post", (sx * 5.5, sy * 5.5, 32.0, 0.25, 0.25, 1.6), STEEL)
        _cuboid("Steel rail", (sx * 5.5, 0, 33.4, 0.2, 11.2, 0.2), STEEL)
        _cuboid("Steel rail", (0, sx * 5.5, 33.4, 11.2, 0.2, 0.2), STEEL)
    _block("Steel collar", 0, 0, 56.0, 8.6, 8.6, 1.0, STEEL, STEEL_LIGHT, bevel=0.06)
    _block("Flare stack", 0, 0, 57.0, 3.0, 3.0, 4.4, GALV, bevel=0.05)
    for box in PURGE_BEACON:
        _cuboid("Green beacon", box, GREEN)
    for sx in (-1, 1):
        _cuboid("Steel cage bar", (sx * 1.7, 0, 57.0, 0.2, 3.6, 6.2), STEEL)
    for y in (-0.45, 0.45):
        _cuboid("Steel ladder rail", (3.72, y - 1.6, 6.4, 0.2, 0.2, 49.0), STEEL_LIGHT)


def _barrier_gate():
    half = BARRIER_GATE["opening"] / 2
    height = BARRIER_GATE["height"]
    top = height - 10.5
    for side in (-1, 1):
        cx = side * (half + 4.5)
        _block("Concrete foundation", side * (half + 4.65), 0, 0, 10.4, 9.4, 2.4, CONCRETE[0], CONCRETE_CAP, bevel=0.08)
        _block("Concrete pier", cx, 0, 2.4, 9.0, 8.04, 9.6, CONCRETE[1], bevel=0.06)
        _block("Steel clad pier", cx, 0, 12.0, 9.0, 8.04, 19.0, STEEL, bevel=0.06)
        _block("Concrete pier", cx, 0, 31.0, 9.0, 8.04, top - 31.0, CONCRETE[3], bevel=0.06)
        for face in (-1, 1):
            _cuboid("Rust cladding", (side * (half + 5.4), face * 4.1, 13.0, 6.0, 0.2, 17.0), RUST[1])
            for r in range(5):
                _cuboid("Rust rib", (side * (half + 3.2 + r * 1.1), face * 4.22, 13.0, 0.42, 0.2, 17.0), RUST[2])
        _cuboid("Steel emitter housing", (side * (half + 0.55), 0, 2.4, 1.2, 3.6, 43.1), STEEL_LIGHT)
        _block("Steel shoulder", side * (half + 5.1), 0, top, 10.2, 8.34, 1.05, STEEL, STEEL_LIGHT, bevel=0.05)
        _block("Concrete corbel", side * (half + 5.65), 0, top + 1.05, 11.3, 8.65, 1.45, CONCRETE[2], CONCRETE_CAP, bevel=0.06)
    bottom = height - 8
    _block("Steel soffit", 0, 0, bottom, 2 * (half + 10.2), 7.25, 1.12, STEEL, bevel=0.04)
    width = 2 * (half + 10.85)
    cuts = (0, 0.18, 0.37, 0.63, 0.82, 1)
    for i, (a, b) in enumerate(zip(cuts, cuts[1:])):
        tone = (CONCRETE[1], RUST[0], STEEL, RUST[0], CONCRETE[1])[i]
        _block("Lintel block", (a + b - 1) * width / 2, 0, bottom + 1.12, (b - a) * width - 0.09, 8.12, 5.98, tone, bevel=0.06)
    _block("Concrete cap slab", 0, 0, height - 0.9, 2 * (half + 11.4), 8.68, 0.9, CONCRETE_CAP, bevel=0.06)
    for face in (-1, 1):
        _cuboid("Sign mount", (0, face * 4.11, height - 6.23, 20.0, 0.17, 4.02), STEEL)
    for box in GATE_GLOW:
        _cuboid("Green emitter", box, GREEN)
    # Filter cartridge crest on two saddles.
    for sx in (-1, 1):
        _cuboid("Steel saddle", (sx * 3.2, 0, height, 1.0, 3.2, 1.0), STEEL)
        _cuboid("Steel flange", (sx * 5.3, 0, height + 0.4, 0.8, 4.6, 4.6), STEEL_LIGHT)
    _cuboid("Filter cartridge", (0, 0, height + 0.6, 9.8, 4.0, 4.0), GALV)
    for sx in (-1, 1):
        _block("Rust finial", sx * 22.2, 0, height, 3.0, 3.0, 3.4, RUST[3], GREEN_DEEP, bevel=0.06)


def _column():
    _block("Rust footing", 0, 0, 0, 7.4, 7.4, 1.6, RUST[2], RUST[3], bevel=0.08)
    _block("Concrete base course", 0, 0, 1.6, 6.2, 6.2, 1.0, CONCRETE[3], CONCRETE_CAP, bevel=0.06)
    _block("Concrete shaft", 0, 0, 2.6, 5.0, 5.0, 7.4, CONCRETE[1], bevel=0.05)
    _block("Concrete shaft", 0, 0, 10.0, 5.0, 5.0, 7.4, CONCRETE[2], bevel=0.05)
    _block("Concrete shaft", 0, 0, 17.4, 5.0, 5.0, 5.4, CONCRETE[0], bevel=0.05)
    for box in COLUMN_BANDS:
        _block("Green band", *box, GREEN, bevel=0.05)
    _block("Steel capital", 0, 0, 22.8, 6.4, 6.4, 1.2, STEEL, STEEL_LIGHT, bevel=0.07)
    _block("Concrete crown", 0, 0, 24.0, 5.4, 5.4, 0.8, CONCRETE_CAP, bevel=0.06)
    for sx in (-1, 1):
        for sy in (-1, 1):
            _cuboid("Steel corner strap", (sx * 2.42, sy * 2.42, 2.6, 0.42, 0.42, 20.2), STEEL)


def _lamp_post():
    _block("Concrete stone footing", 0, 0, 0, 2.2, 2.2, 0.6, CONCRETE[1], CONCRETE_CAP, bevel=0.05)
    corners = ((-0.45, -0.45), (0.45, -0.45), (0.45, 0.45), (-0.45, 0.45))
    for x, y in corners:
        _cuboid("Steel lattice rod", (x, y, 0.6, 0.18, 0.18, 15.4), STEEL_LIGHT)
    for face in range(4):
        (x0, y0), (x1, y1) = corners[face], corners[(face + 1) % 4]
        for k in range(9):
            z0, z1 = 0.9 + k * 1.65, 0.9 + (k + 1) * 1.65
            a, b = ((x0, y0), (x1, y1)) if k % 2 == 0 else ((x1, y1), (x0, y0))
            _axle("Steel lattice brace", (a[0], a[1], z0), (b[0], b[1], z1), 0.06, STEEL, sides=4)
    _cuboid("Steel cap plate", (0, 0, 16.0, 1.4, 1.4, 0.25), STEEL)
    _cuboid("Steel arm", (0, -1.45, 15.7, 0.3, 2.9, 0.3), STEEL)
    _cuboid("Steel lamp head", (0, -2.8, 15.18, 1.5, 1.7, 0.62), STEEL)
    for box in LAMP_LENS:
        _cuboid("Lamp lens", box, LAMP)


def _scrap_heap():
    for i, (box, color) in enumerate((
        ((-2.0, 0.4, 0, 3.6, 3.2, 2.8), RUST[1]), ((1.6, -0.6, 0, 3.0, 3.0, 2.2), GREEN_DEEP),
        ((-1.4, 0.8, 2.8, 2.4, 2.2, 1.8), CONCRETE[3]), ((2.6, 1.7, 0, 3.4, 2.4, 0.9), RUST[3]),
        ((2.8, 1.6, 0.9, 3.0, 2.2, 0.5), STEEL_LIGHT), ((1.5, -0.4, 2.2, 1.8, 1.6, 1.0), RUST[0]),
        ((-3.9, -1.3, 0, 1.4, 1.4, 1.2), DRUM_BLUE),
    )):
        x, y, z, w, d, h = box
        _block("Salvage crate", x, y, z, w, d, h, color, bevel=0.07)
    _cuboid("Steel girder web", (0.4, -2.3, 0, 7.6, 0.3, 0.9), STEEL)
    for z in (0, 0.9):
        _cuboid("Steel girder flange", (0.4, -2.3, z, 7.6, 1.1, 0.18), STEEL_LIGHT)
    _cuboid("Rust sheet", (-0.6, 1.5, 4.6, 3.0, 2.0, 0.22), RUST[2])


def _pipe_gantry():
    half = GANTRY_SPAN / 2
    for sx in (-1, 1):
        cx = sx * half
        _cuboid("Concrete stone footing", (cx, 0, 0, 4.6, 4.6, 0.8), CONCRETE[1])
        for dx in (-1.6, 1.6):
            for dy in (-1.6, 1.6):
                _cuboid("Steel tower leg", (cx + dx, dy, 0.8, 0.45, 0.45, 25.0), STEEL)
        for z in (4.8, 9.6, 14.4, 19.2):
            _cuboid("Steel tower tie", (cx, -1.6, z, 3.6, 0.3, 0.3), STEEL_LIGHT)
            _cuboid("Steel tower tie", (cx, 1.6, z, 3.6, 0.3, 0.3), STEEL_LIGHT)
            _cuboid("Steel tower tie", (cx - 1.6, 0, z, 0.3, 3.6, 0.3), STEEL_LIGHT)
            _cuboid("Steel tower tie", (cx + 1.6, 0, z, 0.3, 3.6, 0.3), STEEL_LIGHT)
    for y in (-1.5, 1.5):
        for z in (21.0, 25.4):
            _cuboid("Steel truss chord", (0, y, z, GANTRY_SPAN + 3.6, 0.4, 0.4), STEEL)
    bays = int(GANTRY_SPAN // 8)
    for k in range(bays + 1):
        x = -half + k * GANTRY_SPAN / bays
        for y in (-1.5, 1.5):
            _cuboid("Steel truss post", (x, y, 21.0, 0.3, 0.3, 4.4), STEEL_LIGHT)
            if k < bays:
                x1 = x + GANTRY_SPAN / bays
                a, b = ((x, y, 21.2), (x1, y, 25.6)) if k % 2 == 0 else ((x, y, 25.6), (x1, y, 21.2))
                _axle("Steel truss brace", a, b, 0.12, STEEL_LIGHT, sides=4)
    x, y, z, r = GANTRY_PIPE
    _axle("Steel green process line", (-half - 1, y, z), (half + 1, y, z), r, GREEN_DEEP, sides=10)
    _axle("Steel return line", (-half - 1, 0.9, 22.3), (half + 1, 0.9, 22.3), 0.6, GALV, sides=10)
    _cuboid("Steel walk deck", (0, 0, 25.8, GANTRY_SPAN + 3.6, 3.4, 0.25), STEEL_LIGHT)


ASSETS = (
    ("ReclaimBattlement", _wall),
    ("ReclaimStackBattlement", _stack_wall),
    ("ReclaimFilterTank", _filter_tank),
    ("ReclaimPipeRack", _pipe_rack),
    ("ReclaimDrumStack", _drum_stack),
    ("ReclaimSump", _sump),
    ("ReclaimPurgeTower", _purge_tower),
    ("ReclaimBarrierGate", _barrier_gate),
    ("ReclaimColumn", _column),
    ("ReclaimLampPost", _lamp_post),
    ("ReclaimScrapHeap", _scrap_heap),
    ("ReclaimPipeGantry", _pipe_gantry),
)
STUDDED = ("ReclaimBattlement", "ReclaimStackBattlement", "ReclaimSump", "ReclaimPurgeTower",
           "ReclaimBarrierGate", "ReclaimColumn", "ReclaimScrapHeap")


def build_assets(kit):
    stud_tiling(kit, STUDDED)
    for name, build in ASSETS:
        kit.begin(name)
        build()
        kit.finish()
