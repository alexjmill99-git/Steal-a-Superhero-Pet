"""Cinder Works (zone 5) generator hooks: a geothermal foundry cut into basalt.

Recorded cues (Fresh 20:45, 25:46-25:54, 27:18-27:36, 34:54.5): charcoal studded
paving runs to a far orange arch, orange bands divide dark pillars at the edges, and
the next region's green shows through the opening. Our design (zone brief): stepped
columnar-basalt cliffs with magma seams in the upper course only and lava falls
behind the far ridges; vent housings, banded piers and slag carts on the margins; a
banded furnace stack landmark near the court; exhaust stacks framing the forward arch.

Painted meshes come from tools/blender_cinder_assets.py (family CinderPaint). Native
Neon overlays are placed from that module's GLOW table so every glowing seam, band
and fire mouth sits exactly on its painted counterpart. The placement helpers here
are shared with world_zones/reclaim.py.
"""

import math

import blender_cinder_assets as cinder_paint
import blender_reclaim_assets as reclaim_paint
from blender_block_gates import Gate
from build_review_world import model, part, prop
from world_art import blender_asset, stud
from world_courts import CourtKit, bay_heights
from world_courts import forward_gate as shared_forward_gate
from world_fields import _clear, _hull, _mark

GLOW = {**cinder_paint.GLOW, **reclaim_paint.GLOW}

# ── Shared placement helpers (also used by reclaim.py) ─────────────────────


def overlay(parent, name, entry, origin, yaw=0.0, scale=(1, 1, 1)):
    """One Neon box (or ring) from a family GLOW entry, on the mesh placed at origin/yaw/scale."""
    x, y, z, w, d, h, color = entry[:7]
    shape = entry[7] if len(entry) > 7 else "block"
    sx, sy, sz = scale
    # Blender (x, y, z) is Roblox local (-x, z, y); see world_art.blender_asset.
    lx, ly, lz = -x * sx, (z + h / 2) * sy, y * sz
    a = math.radians(yaw)
    c, s = math.cos(a), math.sin(a)
    pos = (origin[0] + lx * c + lz * s, origin[1] + ly, origin[2] - lx * s + lz * c)
    if shape == "cylinder":
        item = part(parent, name, pos, (h * sy, w * sx, d * sz), color, "neon", yaw=yaw, roll=90,
                    shape="cylinder", collide=False)
    elif shape == "xcylinder":
        item = part(parent, name, pos, (w * sx, h * sy, d * sz), color, "neon", yaw=yaw, shape="cylinder", collide=False)
    else:
        item = part(parent, name, pos, (w * sx, h * sy, d * sz), color, "neon", yaw=yaw, collide=False)
    prop(item.find("Properties"), "bool", "CastShadow", "false")
    return item


def place(parent, asset, origin, yaw=0.0, scale=1.0, *, cast_shadow=True, glow=True, name=None):
    """Place a painted mesh by its ground pivot and add its Neon overlays."""
    if isinstance(scale, (int, float)):
        scale = (scale, scale, scale)
    item = blender_asset(parent, asset, origin, yaw, scale, name, cast_shadow=cast_shadow)
    if glow:
        for k, entry in enumerate(GLOW.get(asset, ())):
            overlay(parent, f"{asset.removeprefix('Cinder').removeprefix('Reclaim')}Glow{k + 1}", entry, origin, yaw, scale)
    return item


def hull(parent, name, pos, size, yaw=0):
    return _hull(parent, name, pos, size, yaw)


def neon(parent, name, pos, size, color, yaw=0):
    item = part(parent, name, pos, size, color, "neon", yaw=yaw, collide=False)
    prop(item.find("Properties"), "bool", "CastShadow", "false")
    return item


class Plot:
    """Footprint registry: refuses fighting-floor intrusions and overlapping props."""

    def __init__(self, zone):
        self.zone, self.taken = zone, []

    def claim(self, x, z, radius, label=""):
        """Reserve a circle; pieces of one group share a label and may touch each other."""
        _clear(self.zone, x, z, radius)
        for ox, oz, orad, other in self.taken:
            if other != label and math.hypot(x - ox, z - oz) < radius + orad:
                raise ValueError(f"{self.zone.name}: {label} at ({x:.1f}, {z:.1f}) overlaps {other}")
        self.taken.append((x, z, radius, label))
        return x, z

    def segment(self, x0, z0, x1, z1, half_width, label=""):
        """A flush strip only needs to stay off the pockets and lane."""
        steps = max(2, int(math.hypot(x1 - x0, z1 - z0) / 4))
        for k in range(steps + 1):
            t = k / steps
            _clear(self.zone, x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, half_width)


COURSES = (
    # inset, base, height (as fractions of the near or far crest), offset, depth scale, casts shadow
    (4.0, 0, ("near", 0.68), 0, 1.12, True),
    (10.6, ("near", 0.27), ("near", 0.73), 0.45, 1.23, True),
    (20.3, -0.12, ("far", 0.49), 1.0, 1.30, False),
    (24.6, ("far", 0.225), ("far", 0.50), 0.56, 1.24, False),
    (29.5, ("far", 0.47), ("far", 0.53), 0.34, 1.10, False),
)


def escarpment(field, zone, rng, plain, crest, *, fall=None):
    """The zones 1-4 five-course escarpment, with a separate mesh for the top course."""
    cliffs = model(field, "Escarpments")
    edge = zone.width / 2
    count = math.ceil(zone.length / 43)
    span = zone.length / count
    for side in (-1, 1):
        _hull(cliffs, f"Boundary{side}", (side * (edge + 1), 43, zone.start + zone.length / 2), (2.0, 88, zone.length))
        for i in range(count):
            z = zone.start + (i + 0.5) * span
            group = model(cliffs, f"{'East' if side > 0 else 'West'}Ridge{i + 1:02d}")
            crests = {"near": rng.uniform(45, 68), "far": rng.uniform(70, 98)}
            yaw = side * 90
            recess = rng.uniform(-1.1, 1.8)
            length_scale = (span + 1.8) / 32

            def level(value):
                return crests[value[0]] * value[1] if isinstance(value, tuple) else value

            for k, (inset, base, height, offset, depth, shadow) in enumerate(COURSES):
                place(group, crest if k == len(COURSES) - 1 else plain,
                      (side * (edge + inset + recess), level(base), z + offset), yaw,
                      (length_scale, level(height) / 32, depth), cast_shadow=shadow)
            if fall and (i + (side + 1) // 2) % 3 == 1:
                # The upper two tiers and their cascade rise above the far crest.
                far = crests["far"]
                place(group, fall, (side * (edge + 34 + recess), far * 0.6, z + side * 3), yaw,
                      (1.7, (far * 0.4 + 26) / 44.28, 1.3), cast_shadow=False)


def rim_walls(court, zone, kit, start, mid, rear, slot=None, dressing=None):
    """Retaining gallery in studded parts, painted mid battlement and a painted rear crest."""
    width, length = zone.court_width, zone.court_length
    wall = model(court, "TerracedRim")
    bays = max(3, math.ceil(length / 32))
    pitch = length / bays
    for side in (-1, 1):
        for j in range(bays):
            z = start + (j + 0.5) * pitch
            low, high, back = bay_heights(j, side)
            x = side * (width / 2 + 3.1)
            retaining = part(wall, f"LowerGallery{side}_{j}", (x, low / 2 - 0.3, z), (6.2, low + 0.6, pitch + 0.06), kit.stone)
            stud(retaining, ("Left" if side == 1 else "Right",))
            stud(part(wall, f"GalleryCap{side}_{j}", (x, low + 0.57, z), (7.28, 1.14, pitch + 0.16), kit.cap))
            rib = part(wall, f"GalleryRib{side}_{j}", (x - side * 3.25, low * 0.405, z - pitch * 0.29),
                       (4.2, low * 0.81, 4.85), kit.shadow)
            stud(rib, ("Top", "Left", "Right", "Front"))
            stud(part(wall, f"RibCap{side}_{j}", (x - side * 3.25, low * 0.81 + 0.42, z - pitch * 0.29), (4.87, 0.85, 5.48), kit.cap))
            if slot:
                # A glowing slot at the foot of the gallery face, between the ribs.
                neon(wall, f"FootSlot{side}_{j}", (side * (width / 2 - 0.08), 1.25, z + pitch * 0.12), (0.2, 0.75, pitch * 0.5), slot)
            if dressing:
                dressing(wall, side, j, z, low, pitch, width)
            place(wall, mid, (side * (width / 2 + 14.3), 0, z), side * 90, ((pitch + 0.6) / 32, high / 32, 1.12))
            place(wall, rear, (side * (width / 2 + 28.6), -0.8, z + side * 0.4), side * 90,
                  ((pitch + 1.2) / 32, (back + 0.8) / 32, 1.2), cast_shadow=False)
    return wall


def ring(court, zone, wall, asset, start, x, fractions, heights, hull_size):
    for side in (-1, 1):
        for k, frac in enumerate(fractions):
            z = start + zone.court_length * frac
            sy = heights[(k + (side + 1) // 2) % len(heights)]
            px = side * x
            place(wall, asset, (px, 0, z), 0, (1.0, sy, 1.0), name=f"{asset}{side}_{k + 1}")
            hull(wall, f"PierCollision{side}_{k + 1}", (px, hull_size[1] * sy / 2, z), (hull_size[0], hull_size[1] * sy, hull_size[0]))


def wing_faces(zone, z, next_width):
    """The court-facing (x0, x1, face z, height) of the first two gate wing segments, per world_courts.forward_gate."""
    half = 28.8 / 2
    edge = (max(next_width, zone.court_width) + 8) / 2
    wing_start = half + 8.7
    span = (edge - wing_start) / 3
    return ((wing_start, wing_start + span, z - 3.2), (wing_start + span, min(edge, zone.court_width / 2), z - 2.6 - 5.4))


def gate_with_glow(court, zone, kit, z, next_width, asset):
    gate = shared_forward_gate(court, zone, kit, z, next_width)
    for k, entry in enumerate(GLOW[asset]):
        overlay(gate, f"GateGlow{k + 1}", entry, (0, 0, z))
    return gate


# ── Cinder Works data ──────────────────────────────────────────────────────
MAGMA, HOT = cinder_paint.MAGMA, cinder_paint.HOT
NEON_MAGMA = cinder_paint.NEON_MAGMA
FIELD_COLORS = ("4F4A4A", "3E3838", "5E5654", "6E6661", "C4622F")
FIELD_GLOW = MAGMA
BATTLEMENT = "CinderBattlement"
COURT_KIT = CourtKit(
    "4A4547",
    "concrete",
    ("5B5556", "615B5B", "575152", "5E5858"),
    "5E5654",
    "3E3838",
    "6E6661",
    "6A625C",
    MAGMA,
    "6E6661",
    "Reclamation Yard",
    38,
)
GATE = Gate("CinderForgeGate", 28.8, 56, "5E5654", "3E3838", "6E6661", "C4622F", "FF9A4A")
SLAG, SLAG_CRACK = "4A3129", "6E3A24"


# ── Field ──────────────────────────────────────────────────────────────────
def perimeter(field, zone, rng):
    escarpment(field, zone, rng, "CinderBattlement", "CinderSeamBattlement", fall="CinderLavaFall")


def field_kit(field, zone, rng):
    works = model(field, "GeothermalWorks")
    plot = Plot(zone)
    edge, s, length = zone.width / 2, zone.start, zone.length

    # Asymmetric arrival framing, read through Rime's onward arch: a vent and a tall
    # banded pier on one side, a talus spill and a shorter pier on the other.
    arrival = model(works, "ArrivalFrame")
    x, z = plot.claim(25.0, s + 27, 6.0, "arrival vent")
    place(arrival, "CinderVentHousing", (x, 0, z), 60, 1.2)
    for k, (px, dz, sy) in enumerate(((32.0, 42, 1.12), (-29.0, 35, 0.9))):
        x, z = plot.claim(px, s + dz, 4.2, "arrival pier")
        place(arrival, "CinderBandedPier", (x, 0, z), 0, (1.0, sy, 1.0), name=f"ArrivalPier{k + 1}")
        hull(arrival, f"PierCollision{k + 1}", (x, 12.2 * sy, z), (6.4, 24.4 * sy, 6.4))
    x, z = plot.claim(-21.5, s + 22, 4.6, "arrival talus")
    place(arrival, "CinderBasaltTalus", (x, 0, z), 105, 1.45)

    # The banded furnace stack marks the court end from the entrance, its fire mouth
    # turned toward the arriving route.
    stack = model(works, "FurnaceStack")
    big = 1.35
    x, z = plot.claim(-(edge - 36), s + length - 27, 13.5 * big, "furnace stack")
    place(stack, "CinderFurnaceStack", (x, 0, z), -60, big)
    hull(stack, "FirebayCollision", (x, 7 * big, z), (17.0 * big, 14 * big, 17.0 * big), -60)
    hull(stack, "FlueCollision", (x, 37 * big, z), (8.0 * big, 46 * big, 8.0 * big), -60)

    vents = model(works, "EdgeVents")
    for side in (-1, 1):
        for i, frac in enumerate((0.07, 0.29, 0.51, 0.73, 0.90) if side < 0 else (0.18, 0.40, 0.62, 0.84)):
            x, z = plot.claim(side * (edge - 11.5), s + length * frac, 6.0, "vent")
            place(vents, "CinderVentHousing", (x, 0, z), side * 90, 1.25)

    piers = model(works, "BandedPiers")
    for side in (-1, 1):
        for j, frac in enumerate((0.13, 0.35, 0.57, 0.79) if side < 0 else (0.06, 0.28, 0.50, 0.72, 0.94)):
            x, z = plot.claim(side * (edge - 23), s + length * frac, 4.2, "banded pier")
            sy = 0.92 + 0.14 * ((j + side) % 3)
            place(piers, "CinderBandedPier", (x, 0, z), 0, (1.0, sy, 1.0))
            hull(piers, f"PierCollision{side}_{j + 1}", (x, 12.2 * sy, z), (6.4, 24.4 * sy, 6.4))

    # Cooling channels: dark slag banks with a molten core, on the margins only.
    channels = model(works, "CoolingChannels")
    for side in (-1, 1):
        for j, (a, b) in enumerate(((0.04, 0.17), (0.25, 0.42), (0.55, 0.69), (0.77, 0.86))):
            x = side * (edge - 33)
            z0, z1 = s + length * a, s + length * b
            plot.segment(x, z0, x, z1, 2.4, "cooling channel")
            for k in range(int((z1 - z0) // 5) + 1):
                plot.claim(x, z0 + k * 5, 2.4, "cooling channel")
            zc, run = (z0 + z1) / 2, z1 - z0
            _mark(channels, f"SlagBank{side}_{j + 1}", x, zc, 4.6, run, SLAG)
            _mark(channels, f"Crust{side}_{j + 1}", x, zc, 2.4, run - 1.2, "5A3424", y=0.075)
            neon(channels, f"MoltenCore{side}_{j + 1}", (x, 0.1, zc), (1.0, 0.06, run - 3.0), NEON_MAGMA)

    carts = model(works, "SlagCarts")
    for k, (side, frac, count) in enumerate(((1, 0.205, 2), (-1, 0.465, 3), (1, 0.79, 2))):
        x = side * (edge - 44)
        for n in range(count):
            z = s + length * frac + n * 9.0
            plot.claim(x, z, 4.8, f"slag cart train {k + 1}")
            place(carts, "CinderSlagCart", (x, 0, z), 90 + (180 if side < 0 else 0), 1.15, name=f"SlagCart{k + 1}_{n + 1}")

    _islands(field, zone, plot)

    # Low vents in the middle margin band give the floor depth between lane and cliff.
    floor_vents = model(works, "FloorVents")
    placed = 0
    for attempt in range(80):
        if placed == 6:
            break
        side = -1 if placed % 2 else 1
        x, z = side * rng.uniform(62, 82), s + rng.uniform(40, length - 40)
        try:
            plot.claim(x, z, 5.2, "floor vent")
        except ValueError:
            continue
        place(floor_vents, "CinderVentHousing", (x, 0, z), side * 90 + rng.choice((-20, 0, 20)), 0.95,
              name=f"FloorVent{placed + 1}")
        placed += 1

    rubble = model(works, "BasaltTalus")
    for k in range(18):
        side = -1 if k % 2 else 1
        for attempt in range(30):
            x = side * rng.uniform(58, edge - 40)
            z = s + rng.uniform(10, length - 14)
            try:
                plot.claim(x, z, 4.6, "talus")
                break
            except ValueError:
                continue
        else:
            continue
        place(rubble, "CinderBasaltTalus", (x, 0, z), rng.randrange(0, 360, 15), rng.uniform(1.0, 1.7))


def _islands(field, zone, plot):
    """A vent, pier and talus cluster across the floor from each pocket."""
    group = model(field, "FarSideIslands")
    for i, (px, dz) in enumerate(zone.pockets, 1):
        side = -1 if px > 0 else 1
        x, z = side * 70, zone.start + dz + (i - 2) * 6
        plot.claim(x, z, 11, f"island {i}")
        island = model(group, f"Island{i}")
        _mark(island, "Apron", x, z, 15, 21, "3F3939", yaw=side * 6)
        _mark(island, "SlagInlay", x + side * 2.5, z - 2, 3.2, 12, SLAG, yaw=side * 6, y=0.07)
        place(island, "CinderBandedPier", (x + side * 3.4, 0, z - 6), 0, (0.9, 0.86 + 0.1 * i, 0.9))
        hull(island, "PierCollision", (x + side * 3.4, 10.5 + 1.2 * i, z - 6), (5.8, 21 + 2.4 * i, 5.8))
        place(island, "CinderVentHousing", (x - side * 2.4, 0, z + 5.2), side * 90, 1.0)
        place(island, "CinderBasaltTalus", (x + side * 4.2, 0, z + 4.4), 30 * i, 1.25)


# ── Court ──────────────────────────────────────────────────────────────────
def pave_court(court, zone, kit, start):
    from world_courts import pave_court as shared

    shared(court, zone, kit, start)
    inlay = model(court, "CooledSlagInlay")
    width, length = zone.court_width, zone.court_length
    pad_depth = length * 0.78
    approach = start + length * 0.535 - pad_depth / 2
    for side in (-1, 1):
        x = side * (width * 0.37 + 4.6)
        segments = 6
        for k in range(segments):
            run = pad_depth / segments
            z = approach + (k + 0.5) * run
            _mark(inlay, f"Slag{side}_{k + 1}", x, z, 5.2, run - 0.6, SLAG)
            # Dull, cooled cracks: warm but not emissive, so the warnings stay the brightest red.
            jog = 1.1 if k % 2 else -1.1
            _mark(inlay, f"Crack{side}_{k + 1}", x + jog * 0.6, z, 0.4, run * 0.62, SLAG_CRACK, yaw=jog * 6, y=0.075)
            _mark(inlay, f"Spall{side}_{k + 1}", x - jog, z + run * 0.3, 1.6, 0.4, SLAG_CRACK, y=0.075)


def _gallery_seams(wall, side, j, z, low, pitch, width):
    """A stepped magma fissure high on alternate gallery faces (upper courses only)."""
    if j % 2:
        return
    x = side * (width / 2 - 0.08)
    steps = ((-0.08, 0.64), (0.12, 0.73), (0.32, 0.68))
    for k, (fz, fy) in enumerate(steps):
        neon(wall, f"GallerySeam{side}_{j}_{k + 1}", (x, low * fy, z + pitch * fz), (0.2, 0.62, pitch * 0.2), NEON_MAGMA)
        if k:
            y0, y1 = low * steps[k - 1][1], low * fy
            neon(wall, f"GalleryRiser{side}_{j}_{k}", (x, (y0 + y1) / 2, z + pitch * (fz - 0.1)),
                 (0.2, abs(y1 - y0) + 0.62, 0.62), NEON_MAGMA)


def court_rim(court, zone, kit, start):
    wall = rim_walls(court, zone, kit, start, "CinderBattlement", "CinderSeamBattlement", slot=NEON_MAGMA,
                     dressing=_gallery_seams)
    ring(court, zone, wall, "CinderBandedPier", start, 72.5, (0.16, 0.33, 0.50, 0.67, 0.84), (1.05, 1.2, 1.12), (6.4, 24.4))


def cliff_silhouettes(court, zone, kit, start):
    edge, length = zone.court_width / 2, zone.court_length
    bays = max(3, math.ceil(length / 32))
    skyline = model(court, "OuterSkyline")
    for i, (side, frac, scale) in enumerate(((-1, 0.20, 0.72), (1, 0.31, 0.6), (-1, 0.58, 0.84), (1, 0.74, 0.66),
                                             (-1, 0.92, 0.58))):
        z = start + length * frac
        crest = bay_heights(min(bays - 1, int(bays * frac)), side)[2]
        if i % 2 == 0:
            place(skyline, "CinderExhaustStack", (side * (edge + 25 + i % 3), crest - 1.5, z), side * 90, scale, cast_shadow=False)
        else:
            place(skyline, "CinderLavaFall", (side * (edge + 31), crest - 30, z), side * 90, (1.2, 1.0, 1.0), cast_shadow=False)


def forward_gate(court, zone, kit, z, next_width):
    return gate_with_glow(court, zone, kit, z, next_width, "CinderForgeGate")


def court_extra(court, zone, kit, start):
    # Two exhaust stacks frame the forward arch from the court floor behind the apron.
    flues = model(court, "ExhaustStacks")
    gate_z = start + zone.court_length
    for side in (-1, 1):
        x, z = side * 30.5, gate_z - 9.5
        place(flues, "CinderExhaustStack", (x, 0, z), 0, (1.0, 1.06, 1.0), name=f"ExhaustStack{side}")
        hull(flues, f"StackCollision{side}", (x, 36, z), (7.6, 72, 7.6))
    # Stepped magma seams high on the rear wing walls, as on the gallery.
    seams = model(court, "RearWallSeams")
    for side in (-1, 1):
        for r, (a, b, face) in enumerate(wing_faces(zone, gate_z, 240)):
            run = b - a
            steps = ((0.12, 27.5), (0.36, 30.2), (0.62, 28.4), (0.86, 31.0)) if r == 0 else ((0.2, 33.0), (0.55, 35.4))
            for k, (fx, y) in enumerate(steps):
                x = side * (a + run * fx)
                neon(seams, f"WingSeam{side}_{r}_{k + 1}", (x, y, face - 0.1), (run * 0.22, 0.62, 0.2), NEON_MAGMA)
                if k:
                    px, py = steps[k - 1]
                    xr = side * (a + run * (fx - 0.11))
                    neon(seams, f"WingRiser{side}_{r}_{k}", (xr, (py + y) / 2, face - 0.1),
                         (0.62, abs(y - py) + 0.62, 0.2), NEON_MAGMA)
