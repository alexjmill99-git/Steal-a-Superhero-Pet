"""Reclamation Yard (zone 6) generator hooks: a chemical reclamation plant.

Recorded cues (Fresh 26:44-27:25, 35:03-36:52, 39:39-39:45): a broad red disc lands
on a gray studded court between near columns; green-lit bands, rusty wall panels and
a green barrier sit beyond it; the player kites scavenger groups in a fenced yard with
acid pools, drums and pipes, and at 36:52 the reward and opened gate share the frame.
Our design (zone brief): rusted corrugated wall panels stepping up to a skyline of
plant towers; filter tanks with green gauges, pipe racks, drum stacks, edge sumps and
lamp posts lining two continuous kiting loops around the pockets; two overhead pipe
gantries; a purge tower landmark; a gray studded court inside green-banded columns
with a green energy barrier along the rear walls.

Painted meshes come from tools/blender_reclaim_assets.py (family ReclaimPaint). The
placement helpers are shared with world_zones/cinder.py.
"""

import math

import blender_reclaim_assets as paint
from blender_block_gates import Gate
from build_review_world import model, part, prop
from world_courts import CourtKit, bay_heights
from world_fields import _mark
from world_art import stud
from world_zones.cinder import Plot, escarpment, gate_with_glow, hull, neon, place, rim_walls, ring, wing_faces

GREEN = paint.GREEN
NEON_GREEN = paint.NEON_GREEN
RUST_PANEL, RUST_RIB, PANEL_TRIM = "8A4E2E", "7A4529", "5F6662"
FIELD_COLORS = ("6B7068", "4C514D", "7E837D", "AAB0A8", "5E9E3C")
FIELD_GLOW = GREEN
BATTLEMENT = "ReclaimBattlement"
COURT_KIT = CourtKit(
    "6D726D",
    "concrete",
    ("8D918E", "959995", "8A8F8B", "92968F"),
    "7E837D",
    "4C514D",
    "B3B8B0",
    "5F6662",
    GREEN,
    "9C5A34",
    "Conductor Terrace",
    40,
)
GATE = Gate("ReclaimBarrierGate", 28.8, 56, "7F857E", "4E534F", "A2A89F", "6FB043", "9BF06A")
WALK, WALK_EDGE = "5D6259", "858C80"


def _loop(plot, parent, name, points):
    """A flush walkway band through `points` (closed), checked against pockets and lane."""
    for i, (a, b) in enumerate(zip(points, points[1:] + points[:1])):
        (x0, z0), (x1, z1) = a, b
        plot.segment(x0, z0, x1, z1, 2.0, name)
        for k in range(int(math.hypot(x1 - x0, z1 - z0) // 4) + 1):
            t = k * 4 / max(1e-6, math.hypot(x1 - x0, z1 - z0))
            plot.taken.append((x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, 2.0, name))
        dx, dz = x1 - x0, z1 - z0
        run = math.hypot(dx, dz)
        yaw = -math.degrees(math.atan2(dz, dx))
        x, z = (x0 + x1) / 2, (z0 + z1) / 2
        _mark(parent, f"{name}Edge{i + 1}", x, z, run + 0.7, 3.8, WALK_EDGE, yaw=yaw)
        _mark(parent, f"{name}Walk{i + 1}", x, z, run + 0.9, 3.0, WALK, yaw=yaw, y=0.07)


def _arc(cx, cz, radius, a0, a1, steps):
    return [(cx + radius * math.cos(math.radians(a0 + (a1 - a0) * k / steps)),
             cz + radius * math.sin(math.radians(a0 + (a1 - a0) * k / steps))) for k in range(steps + 1)]


def _kiting_loops(field, zone, plot):
    """Two continuous loops: west around pockets 1 and 3, east around pocket 2."""
    s = zone.start
    loops = model(field, "KitingLoops")
    (p1x, p1z), (p2x, p2z), (p3x, p3z) = zone.pockets
    r = 26
    west = _arc(p1x, s + p1z, r, 0, -180, 12) + _arc(p3x, s + p3z, r, 180, 0, 12)
    east = _arc(p2x, s + p2z - 40, r, 180, 360, 12) + _arc(p2x, s + p2z + 40, r, 0, 180, 12)
    _loop(plot, loops, "WestLoop", west)
    _loop(plot, loops, "EastLoop", east)
    # Lamp posts stand just outside each loop, never on the lane side.
    lamps = model(loops, "LampPosts")
    spots = [(p1x - r - 5, s + p1z + 34), (p1x - r - 5, s + p1z + 116), (p3x - r - 5, s + p3z - 112),
             (p3x - r - 5, s + p3z - 30), (p1x - 4, s + p1z - r - 6), (p3x + 4, s + p3z + r + 6),
             (p2x + r + 5, s + p2z - 20), (p2x + r + 5, s + p2z + 30), (p2x - 6, s + p2z - 40 - r - 6),
             (p2x + 6, s + p2z + 40 + r + 6)]
    for k, (x, z) in enumerate(spots):
        plot.claim(x, z, 1.8, "lamp post")
        yaw = 90 if x > 0 else -90
        place(lamps, "ReclaimLampPost", (x, 0, z), yaw, 1.0, name=f"LampPost{k + 1}")
        hull(lamps, f"LampCollision{k + 1}", (x, 8, z), (1.2, 16, 1.2))


def perimeter(field, zone, rng):
    escarpment(field, zone, rng, "ReclaimBattlement", "ReclaimStackBattlement")


def field_kit(field, zone, rng):
    plant = model(field, "ReclamationWorks")
    plot = Plot(zone)
    edge, s, length = zone.width / 2, zone.start, zone.length

    # Asymmetric arrival framing, read through Cinder's forge arch: a filter tank and a
    # tall green-banded column on one side, drums and a shorter column on the other.
    arrival = model(plant, "ArrivalFrame")
    x, z = plot.claim(25.5, s + 28, 5.4, "arrival tank")
    place(arrival, "ReclaimFilterTank", (x, 0, z), 60, 0.92)
    hull(arrival, "TankCollision", (x, 8, z), (7.8, 16, 7.8))
    for k, (px, dz, sy) in enumerate(((32.0, 46, 1.14), (-29.0, 36, 0.92))):
        x, z = plot.claim(px, s + dz, 4.2, "arrival column")
        place(arrival, "ReclaimColumn", (x, 0, z), 0, (1.0, sy, 1.0), name=f"ArrivalColumn{k + 1}")
        hull(arrival, f"ColumnCollision{k + 1}", (x, 12.4 * sy, z), (6.4, 24.8 * sy, 6.4))
    x, z = plot.claim(-21.5, s + 21, 5.0, "arrival drums")
    place(arrival, "ReclaimDrumStack", (x, 0, z), 75, 1.0)

    tower = model(plant, "PurgeTower")
    big = 1.25
    x, z = plot.claim(edge - 32, s + length - 27, 10.6 * big, "purge tower")
    place(tower, "ReclaimPurgeTower", (x, 0, z), 90 + 30, big)
    hull(tower, "BaseCollision", (x, 3.2 * big, z), (15.0 * big, 6.4 * big, 15.0 * big), 120)
    hull(tower, "CoreCollision", (x, 33 * big, z), (8.4 * big, 54 * big, 8.4 * big), 120)

    _kiting_loops(field, zone, plot)

    gantries = model(plant, "PipeGantries")
    for k, dz in enumerate((146, 285)):
        z = s + dz
        for side in (-1, 1):
            plot.claim(side * paint.GANTRY_SPAN / 2, z, 3.4, "gantry tower")
            hull(gantries, f"TowerCollision{k + 1}_{side}", (side * paint.GANTRY_SPAN / 2, 13, z), (4.0, 26, 4.0))
        place(gantries, "ReclaimPipeGantry", (0, 0, z), 0, 1.0, cast_shadow=False, name=f"PipeGantry{k + 1}")

    racks = model(plant, "PipeRacks")
    for side in (-1, 1):
        for k, dz in enumerate((22, 50, 78, 106, 186, 214, 242, 316, 344, 372) if side < 0 else (30, 58, 86, 114, 178, 206, 234, 262, 318, 346)):
            x, z = plot.claim(side * (edge - 9.5), s + dz, 3.2, "pipe rack")
            place(racks, "ReclaimPipeRack", (x, 0, z), 90, 1.0, name=f"PipeRack{side}_{k + 1}")

    tanks = model(plant, "FilterTanks")
    for side in (-1, 1):
        for k, dz in enumerate((36, 120, 200, 262, 334) if side < 0 else (44, 128, 196, 300)):
            x, z = plot.claim(side * (edge - 21), s + dz, 5.4, "filter tank")
            place(tanks, "ReclaimFilterTank", (x, 0, z), side * 90, 1.0 + 0.08 * ((k + side) % 3),
                  name=f"FilterTank{side}_{k + 1}")
            hull(tanks, f"TankCollision{side}_{k + 1}", (x, 8.5, z), (8.4, 17, 8.4))

    sumps = model(plant, "EdgeSumps")
    for side in (-1, 1):
        for k, dz in enumerate((78, 160, 298, 372) if side < 0 else (88, 160, 240, 330)):
            x, z = plot.claim(side * (edge - 34), s + dz, 8.6, "edge sump")
            place(sumps, "ReclaimSump", (x, 0, z), side * 90, 1.0, name=f"Sump{side}_{k + 1}")

    _islands(field, zone, plot)

    salvage = model(plant, "SalvageStacks")
    spots = ((-80, 24), (-79, 120), (-82, 238), (-80, 330), (-90, 400), (78, 20), (80, 126), (79, 274), (82, 392),
             (60, 60), (62, 336))
    for k, (x, dz) in enumerate(spots):
        z = s + dz
        try:
            plot.claim(x, z, 5.0, "salvage")
        except ValueError:
            continue
        asset = "ReclaimDrumStack" if k % 2 == 0 else "ReclaimScrapHeap"
        place(salvage, asset, (x, 0, z), rng.randrange(0, 360, 15), 1.0 + 0.1 * (k % 3), name=f"{asset[7:]}{k + 1}")


def _islands(field, zone, plot):
    """A tank, drum and scrap cluster across the floor from each pocket."""
    group = model(field, "FarSideIslands")
    for i, (px, dz) in enumerate(zone.pockets, 1):
        side = -1 if px > 0 else 1
        x = side * (86 if side < 0 else 72)
        z = zone.start + dz + (i - 2) * 6
        plot.claim(x, z, 10.5, f"island {i}")
        island = model(group, f"Island{i}")
        _mark(island, "Apron", x, z, 15, 21, "5A5F57", yaw=side * 6)
        place(island, "ReclaimFilterTank", (x + side * 2.6, 0, z - 4), side * 90, 0.82)
        hull(island, "TankCollision", (x + side * 2.6, 7, z - 4), (7.0, 14, 7.0))
        place(island, "ReclaimDrumStack", (x - side * 3.4, 0, z + 5.4), 90 * i, 0.95)
        place(island, "ReclaimScrapHeap", (x + side * 3.6, 0, z + 6.2), 40 * i, 0.9)


# ── Court ──────────────────────────────────────────────────────────────────
def _gallery_cladding(wall, side, j, z, low, pitch, width):
    """Rusted corrugated panels on the upper gallery face, between the ribs."""
    face = side * (width / 2)
    z0, z1 = z - pitch * 0.2, z + pitch * 0.47
    y0, y1 = low * 0.42, low * 0.9
    zc, run, yc, rise = (z0 + z1) / 2, z1 - z0, (y0 + y1) / 2, y1 - y0
    sheet = part(wall, f"RustSheet{side}_{j}", (face - side * 0.15, yc, zc), (0.3, rise, run), RUST_PANEL, collide=False)
    stud(sheet, ("Left" if side == 1 else "Right",))
    for k in range(int(run // 2.4)):
        rz = z0 + 1.2 + k * 2.4
        part(wall, f"RustRib{side}_{j}_{k + 1}", (face - side * 0.42, yc, rz), (0.26, rise, 0.5), RUST_RIB, "metal",
             collide=False)
    for n, y in enumerate((y0, y1)):
        part(wall, f"PanelTrim{side}_{j}_{n + 1}", (face - side * 0.5, y, zc), (0.4, 0.55, run + 0.3), PANEL_TRIM, "metal",
             collide=False)


def court_rim(court, zone, kit, start):
    wall = rim_walls(court, zone, kit, start, "ReclaimBattlement", "ReclaimStackBattlement", slot=NEON_GREEN,
                     dressing=_gallery_cladding)
    ring(court, zone, wall, "ReclaimColumn", start, 72.5, (0.16, 0.33, 0.50, 0.67, 0.84), (1.06, 1.18, 1.1), (6.4, 24.8))


def cliff_silhouettes(court, zone, kit, start):
    edge, length = zone.court_width / 2, zone.court_length
    bays = max(3, math.ceil(length / 32))
    skyline = model(court, "OuterSkyline")
    for i, (side, frac, asset, scale) in enumerate((
        (-1, 0.18, "ReclaimFilterTank", 1.7), (1, 0.30, "ReclaimPurgeTower", 0.62), (-1, 0.62, "ReclaimPurgeTower", 0.7),
        (1, 0.78, "ReclaimFilterTank", 1.9), (-1, 0.92, "ReclaimFilterTank", 1.5),
    )):
        z = start + length * frac
        crest = bay_heights(min(bays - 1, int(bays * frac)), side)[2]
        place(skyline, asset, (side * (edge + 25 + i % 3), crest - 1.0, z), side * 90, scale, cast_shadow=False)


def forward_gate(court, zone, kit, z, next_width):
    return gate_with_glow(court, zone, kit, z, next_width, "ReclaimBarrierGate")


def court_extra(court, zone, kit, start):
    """A green energy barrier along the rear walls either side of the onward arch."""
    gate_z = start + zone.court_length
    barrier = model(court, "RearBarrier")
    faces = wing_faces(zone, gate_z, 244)
    runs = [(a + 0.8, b - (0.6 if r == 0 else 2.0), face - 1.1) for r, (a, b, face) in enumerate(faces)]
    for side in (-1, 1):
        for r, ((a, b, z), (wa, wb, face)) in enumerate(zip(runs, faces)):
            # Rusted cladding on the wing wall above the barrier.
            sheet = part(barrier, f"WingSheet{side}_{r}", (side * (wa + wb) / 2, 24.5, face - 0.15), (wb - wa - 0.4, 15, 0.3),
                         RUST_PANEL, collide=False)
            stud(sheet, ("Front",))
            for k in range(int((wb - wa) // 2.4)):
                part(barrier, f"WingRib{side}_{r}_{k + 1}", (side * (wa + 1.2 + k * 2.4), 24.5, face - 0.42), (0.5, 15, 0.26),
                     RUST_RIB, "metal", collide=False)
            for n, y in enumerate((17.0, 32.0)):
                part(barrier, f"WingTrim{side}_{r}_{n + 1}", (side * (wa + wb) / 2, y, face - 0.5), (wb - wa, 0.55, 0.4),
                     PANEL_TRIM, "metal", collide=False)
            posts = max(2, round((b - a) / 11) + 1)
            for k in range(posts):
                x = side * (a + (b - a) * k / (posts - 1))
                part(barrier, f"Emitter{side}_{r}_{k}", (x, 7.5, z), (1.1, 15, 1.1), "4E534F", "metal", collide=False)
                neon(barrier, f"EmitterLight{side}_{r}_{k}", (x, 7.5, z - 0.58), (0.4, 13.6, 0.12), NEON_GREEN)
                part(barrier, f"EmitterFoot{side}_{r}_{k}", (x, 0.5, z), (1.8, 1.0, 1.8), "5F6662", collide=False)
            width = b - a - 0.4
            field = part(barrier, f"Field{side}_{r}", (side * (a + b) / 2, 7.6, z + 0.1), (width, 12.4, 0.25), NEON_GREEN,
                         "neon", collide=False)
            props = field.find("Properties")
            prop(props, "float", "Transparency", 0.68)
            prop(props, "bool", "CastShadow", "false")
            part(barrier, f"Rail{side}_{r}", (side * (a + b) / 2, 14.6, z), (b - a, 0.6, 1.0), "5F6662", "metal", collide=False)
    # Lamp posts light the two front corners; drums wait by the rear corners.
    corners = model(court, "CourtCorners")
    for side in (-1, 1):
        place(corners, "ReclaimLampPost", (side * 66, 0, start + 9), 180, 1.1, name=f"CornerLamp{side}")
        place(corners, "ReclaimDrumStack", (side * 66, 0, gate_z - 22), side * 90, 1.0, name=f"CornerDrums{side}")
