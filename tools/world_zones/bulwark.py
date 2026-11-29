"""Bulwark Span (zone 8) generator hooks: a besieged stone causeway over a misty gorge.

Authored design under the owner's 28 November 2026 decision; there is no footage of
this zone, so reference parity stays Open. The target is the zone 8 entry in
reference-analysis/build/production/world-one-zones-5-10-design.md:

- slate flagstone floor with darker mortar bands at the margins;
- crenellated battlements stepping down toward the gorge, with mist below;
- buttress towers carrying amber braziers, navy banners trimmed in amber between them;
- arched viaduct spans receding in the far silhouette;
- a twin-drum gatehouse keep as the landmark near the court end;
- a round bastion court with buttress piers, shield racks and braziers;
- a portcullis forward arch that frames Meridian Reach beyond.

The geometry is the painted BulwarkPaint family (tools/blender_bulwark_assets.py).
Native parts carry the floor, hulls, flush flagstones, mist planes and the amber
coal beds. See world_zones/__init__.py for the hook names.
"""

import math

from blender_block_gates import Gate
from blender_bulwark_assets import (
    BRAZIER_COALS,
    GATE_HEIGHT,
    GATE_OPENING,
    KEEP_BRAZIER,
    PARAPET_FRONT,
    PIER_SCONCE,
    SHIELD_RACK_WIDTH,
    TOWER_BRAZIER,
)
from build_review_world import model, part, plate, prop
from world_art import blender_asset, stud
from world_courts import CourtKit
from world_fields import _clear, _hull
from world_zones.conductor import facing, flush, glow, glow_disc, hull, local, painted_gate

FIELD_COLORS = ("756F67", "58534D", "8C857C", "BFB8AC", "D9A441")
FIELD_GLOW = "F5C04F"
# The painted curtain wall folds across the field end around the court doorway.
BATTLEMENT = "BulwarkWallRidge"
COURT_KIT = CourtKit(
    "756F67",
    "concrete",
    ("8A837A", "918A80", "857E75", "8D867C"),
    "8C857C",
    "58534D",
    "C2BBAF",
    "D9A441",
    "F5C04F",
    "B1AA9E",
    "Meridian Reach",
    42,
)
GATE = Gate("BulwarkGate", GATE_OPENING, GATE_HEIGHT, "8C857C", "58534D", "A59D92", "B1AA9E", "F5C04F")

MORTAR = "58534D"
FLAGS = ("7B756C", "837C73", "766F67", "7F7970")
AMBER = "F6B24A"
MIST, WISP = "C9D2D7", "DDE4E8"
WALL_FRONT = -5.6          # BulwarkWallRidge front face before scaling
VIADUCT_LENGTH = 48.0


def _coals(parent, name, origin, yaw, scale, coals):
    x, y, z, r = coals
    return glow_disc(parent, name, local(origin, yaw, scale, x, y, z + 0.1), 2 * r * scale * 0.94, 0.2, AMBER)


def _flame(parent, name, pos, scale):
    # Emissive geometry only: two crossed amber tongues above the coal bed.
    for k, yaw in enumerate((20, 110)):
        glow(parent, f"{name}{k + 1}", (pos[0], pos[1] + 0.75 * scale, pos[2]), (1.3 * scale, 1.5 * scale, 0.22),
             "FFD27A", yaw=yaw)


# ── Field ───────────────────────────────────────────────────────────────────
def floor(field, zone):
    """Studded slate causeway with flagstone margins over darker mortar."""
    edge = zone.width / 2
    stud(plate(field, "Floor", 0, zone.start + zone.length / 2, zone.width, zone.length, FIELD_COLORS[0], "plastic"))
    flags = model(field, "MarginFlagstones")
    rows = round(zone.length / 9.6)
    pitch = zone.length / rows
    for side in (-1, 1):
        flush(flags, f"MortarBed{side}", side * (edge - 12.6), zone.start + zone.length / 2, 25.2, zone.length,
              MORTAR, y=0.05, studs=False)
        for r in range(rows):
            z = zone.start + (r + 0.5) * pitch
            widths = (8.4, 8.4, 8.4) if r % 2 == 0 else (4.2, 8.4, 8.4, 4.2)
            x = edge - 25.2
            for c, w in enumerate(widths):
                flush(flags, f"Flag{side}_{r + 1}_{c + 1}", side * (x + w / 2), z, w - 0.42, pitch - 0.42,
                      FLAGS[(r * 3 + c * 5 + (side > 0)) % 4], y=0.12)
                x += w


def perimeter(field, zone, rng):
    """Parapet at the edge, two lower walls stepping down into the mist, and the gorge."""
    rim = model(field, "Causeway")
    edge = zone.width / 2
    count = math.ceil(zone.length / 32)
    span = zone.length / count
    ls = (span + 0.5) / 32
    for side in (-1, 1):
        _hull(rim, f"Boundary{side}", (side * (edge + 1), 43, zone.start + zone.length / 2), (2.0, 88, zone.length))
        for i in range(count):
            z = zone.start + (i + 0.5) * span
            bay = model(rim, f"{'East' if side > 0 else 'West'}Bay{i + 1:02d}")
            yaw = side * 90
            front = -PARAPET_FRONT
            blender_asset(bay, "BulwarkParapetRidge", (side * (edge + front), 0, z), yaw, (ls, 1.0, 1.0))
            drop = rng.uniform(-0.8, 0.8)
            blender_asset(bay, "BulwarkParapetRidge", (side * (edge + front + 10.4), -8.6 + drop, z + 0.4), yaw,
                          (ls, 1.0, 1.05), cast_shadow=False)
            blender_asset(bay, "BulwarkParapetRidge", (side * (edge + front + 21.2), -17.4 + drop, z - 0.4), yaw,
                          (ls, 1.0, 1.05), cast_shadow=False)
            turn = 180 if i % 2 else 0
            blender_asset(bay, "BulwarkGorgeRidge", (side * (edge + 19.5), -44, z), yaw + turn, (ls, 1.12, 1.0),
                          cast_shadow=False)
            blender_asset(bay, "BulwarkGorgeRidge", (side * (edge + 33.0), -52, z + 3), yaw + 180 - turn,
                          (ls, 1.1, 1.1), cast_shadow=False)
        _gorge(rim, zone, side, rng)


def _gorge(rim, zone, side, rng):
    """Mist and the far viaduct on one side of the causeway; the gorge stays open beyond."""
    edge = zone.width / 2
    gorge = model(rim, f"{'East' if side > 0 else 'West'}Gorge")
    # The mist runs from the zone 7 court to the end of this court.
    z0, z1 = zone.start - 220, zone.start + zone.length + zone.court_length
    mist = part(gorge, "MistFloor", (side * (edge + 175), -21.5, (z0 + z1) / 2), (330, 1.0, z1 - z0), MIST,
                collide=False)
    wisp = part(gorge, "MistVeil", (side * (edge + 195), -8.5, (z0 + z1) / 2), (290, 0.5, z1 - z0), WISP,
                collide=False)
    for item, transparency in ((mist, 0.08), (wisp, 0.7)):
        prop(item.find("Properties"), "float", "Transparency", transparency)
        prop(item.find("Properties"), "bool", "CastShadow", "false")
    # East: an intact viaduct close in. West: a farther, broken one.
    far = side > 0
    x = side * (edge + (118 if far else 150))
    scale = (1.0, 1.3, 1.0) if far else (1.0, 1.18, 1.0)
    base = -26 if far else -27
    n = math.ceil((zone.length + 72) / VIADUCT_LENGTH)
    first = zone.start - 24
    for k in range(n):
        if not far and k % 4 == 2:
            continue
        z = first + (k + 0.5) * VIADUCT_LENGTH
        blender_asset(gorge, "BulwarkViaduct", (x, base, z), side * 90, scale, cast_shadow=False)
    for z in (first - 14, first + n * VIADUCT_LENGTH + 14):
        # Abutments carry the viaduct ends into the gorge wall.
        blender_asset(gorge, "BulwarkGorgeRidge", (x + side * 6, -44, z), side * 90 + 90, (1.3, 2.4, 1.6),
                      cast_shadow=False)


def _tower(parent, name, x, z, yaw, scale):
    group = model(parent, name)
    origin = (x, 0, z)
    blender_asset(group, "BulwarkTower", origin, yaw, (scale, scale, scale))
    hull(group, "TowerCollision", local(origin, yaw, scale, 0, 0, 0), yaw, (9.4 * scale, 34 * scale, 9.4 * scale))
    coals = local(origin, yaw, scale, *TOWER_BRAZIER[:3])
    _coals(group, "BrazierCoals", origin, yaw, scale, TOWER_BRAZIER)
    _flame(group, "BrazierFlame", coals, scale)
    return group


def _banner(parent, name, x, y, z, yaw, scale=1.0):
    blender_asset(parent, "BulwarkBanner", (x, y, z), yaw, (scale, scale, scale), name=name)


def _brazier(parent, name, zone, x, z, scale=1.0, check=True):
    if check:
        _clear(zone, x, z, 1.9 * scale)
    group = model(parent, name)
    origin = (x, 0, z)
    blender_asset(group, "BulwarkBrazier", origin, 0, (scale, scale, scale))
    hull(group, "BrazierCollision", origin, 0, (3.4 * scale, 4.6 * scale, 3.4 * scale))
    coals = local(origin, 0, scale, *BRAZIER_COALS[:3])
    _coals(group, "Coals", origin, 0, scale, BRAZIER_COALS)
    _flame(group, "Flame", coals, scale)
    return group


def _rack(parent, name, zone, x, z, yaw, check=True):
    if check:
        _clear(zone, x, z, SHIELD_RACK_WIDTH / 2 + 0.6)
    group = model(parent, name)
    blender_asset(group, "BulwarkShieldRack", (x, 0, z), yaw)
    hull(group, "RackCollision", (x, 0, z), yaw, (SHIELD_RACK_WIDTH + 0.6, 5.6, 2.8))
    return group


def _rubble(parent, name, zone, x, z, scale, yaw, check=True):
    if check:
        _clear(zone, x, z, 3.9 * scale)
    group = model(parent, name)
    blender_asset(group, "BulwarkTalus", (x, 0, z), yaw, (scale, scale, scale))
    hull(group, "RubbleCollision", (x, 0, z), yaw, (6.4 * scale, 2.4 * scale, 5.4 * scale))
    return group


def _standard(parent, name, zone, x, z, yaw):
    _clear(zone, x, z, 3.2)
    group = model(parent, name)
    blender_asset(group, "BulwarkStandard", (x, 0, z), yaw)
    hull(group, "PlinthCollision", (x, 0, z), yaw, (4.4, 2.8, 4.4))
    hull(group, "PoleCollision", (x, 0, z), yaw, (0.8, 15.0, 0.8), lift=2.8)
    return group


def _barricade(parent, name, zone, x, z, yaw):
    _clear(zone, x, z, 4.3)
    group = model(parent, name)
    blender_asset(group, "BulwarkBarricade", (x, 0, z), yaw)
    hull(group, "BarricadeCollision", (x, 0, z), yaw, (8.4, 2.9, 3.4))
    return group


def field_kit(field, zone, rng):
    edge = zone.width / 2
    start, length = zone.start, zone.length
    works = model(field, "BesiegedSpan")

    # Buttress towers rise behind the parapet; banners hang between them.
    bastions = model(works, "ButtressTowers")
    fractions = (0.06, 0.27, 0.48, 0.69, 0.90)
    for side in (-1, 1):
        zs = [start + length * f + side * 7 for f in fractions]
        for k, z in enumerate(zs):
            _tower(bastions, f"Tower{side}_{k + 1}", side * (edge + 11), z, side * 90, 1.0 + 0.06 * ((k + (side > 0)) % 3))
        for k, (a, b) in enumerate(zip(zs, zs[1:])):
            _banner(bastions, f"Banner{side}_{k + 1}", side * (edge - 0.6), 1.4, (a + b) / 2, side * 90)

    # Siege furniture on the flagstone margins: braziers, shield racks and rubble.
    camp = model(works, "MarginCamp")
    for side in (-1, 1):
        for j in range(8):
            z = start + (j + 0.5) * length / 8 + side * 11 + rng.uniform(-2.5, 2.5)
            kind = (j + (side > 0)) % 3
            if kind == 0:
                _brazier(camp, f"Brazier{side}_{j + 1}", zone, side * (edge - 7.5), z, 1.15)
            elif kind == 1:
                _rack(camp, f"ShieldRack{side}_{j + 1}", zone, side * (edge - 9.5), z, side * 90 + rng.uniform(-6, 6))
            else:
                _rubble(camp, f"Rubble{side}_{j + 1}", zone, side * (edge - rng.uniform(13, 18)), z,
                        rng.uniform(1.0, 1.4), rng.randrange(360))

    # Siege remains in the midfield: rally standards, barricades, rubble and braziers,
    # all between the pockets and outside the centre lane.
    mid = model(works, "MidfieldSiege")
    sites = ((30, 60), (-28, 120), (26, 170), (-34, 192), (30, 262), (-24, 250), (36, 322), (-28, 400), (58, 118),
             (-60, 300))
    for k, (x, dz) in enumerate(sites):
        z = start + dz
        side = 1 if x > 0 else -1
        group = model(mid, f"Post{k + 1}")
        kind = k % 4
        if kind == 0:
            _standard(group, "Standard", zone, x, z, facing(-side, -0.5))
            _barricade(group, "Barricade", zone, x + side * 2, z + 6.5, 90 + side * 25)
        elif kind == 1:
            _barricade(group, "BarricadeA", zone, x - 3, z, side * 35)
            _barricade(group, "BarricadeB", zone, x + 3.5, z + 6, -side * 30)
            _rubble(group, "Rubble", zone, x + side * 6, z - 5, 1.1, 50 * k)
        elif kind == 2:
            _brazier(group, "Brazier", zone, x, z, 1.15)
            _rubble(group, "Rubble", zone, x - side * 5, z + 3, 1.25, 30 * k)
            _rack(group, "ShieldRack", zone, x + side * 4, z - 5, facing(-side, -0.3))
        else:
            _standard(group, "Standard", zone, x, z, facing(-side, -0.3))
            _rubble(group, "Rubble", zone, x + side * 4.5, z + 4, 0.95, 80 * k)

    # The twin-drum gatehouse keep stands beside the court end.
    keep = model(works, "GatehouseKeep")
    x, z, yaw = edge - 34, start + length - 32, 30
    _clear(zone, x, z, 21)
    origin = (x, 0, z)
    blender_asset(keep, "BulwarkKeep", origin, yaw)
    hull(keep, "GatehouseCollision", origin, yaw, (19.0, 31.0, 13.6))
    for side in (-1, 1):
        hull(keep, f"DrumCollision{side}", local(origin, yaw, 1.0, side * 13.0, 0, 0), yaw, (15.0, 42.0, 15.0))
    coals = local(origin, yaw, 1.0, *KEEP_BRAZIER[:3])
    _coals(keep, "KeepBrazierCoals", origin, yaw, 1.0, KEEP_BRAZIER)
    _flame(keep, "KeepBrazierFlame", coals, 1.3)

    # Braziers flank the bastion doorway.
    door = model(works, "DoorwayBraziers")
    for side in (-1, 1):
        _brazier(door, f"DoorBrazier{side}", zone, side * 18.5, start + length - 6.5, 1.25)


def islands(field, zone, rng):
    """A small siege post across from each pocket fills the far side of the floor."""
    group = model(field, "SiegePosts")
    for i, (px, dz) in enumerate(zone.pockets, 1):
        side = -1 if px > 0 else 1
        x, z = side * 74, zone.start + dz + (i - 2) * 6
        _clear(zone, x, z, 11)
        post = model(group, f"Post{i}")
        flush(post, "MortarApron", x, z, 17, 21, MORTAR, yaw=side * 5, studs=False)
        for r in range(3):
            for c in range(2):
                flush(post, f"Flag{r + 1}_{c + 1}", x + (c - 0.5) * 8.2, z + (r - 1) * 6.8, 7.8, 6.4,
                      FLAGS[(r + c + i) % 4], yaw=side * 5, y=0.1)
        _rack(post, "ShieldRack", zone, x + side * 1.5, z - 5.5, facing(-side, 0.3))
        _brazier(post, "Brazier", zone, x - side * 4.5, z + 4.5, 1.1)
        _rubble(post, "Rubble", zone, x + side * 4.0, z + 6.0, 0.9, 60 * i)


# ── Court: the round bastion ────────────────────────────────────────────────
def _outline(zone, start):
    """Half of the bastion's chamfered plan, as (x, z) wall vertices on the +X side.

    The long walls stand on the court floor's edge (x 82): gameplay bounds come from the
    Floor part, so no wall may enclose floor that a player cannot reach or leave floor
    outside the walls reachable.
    """
    return ((24.0, start + 0.5), (82.0, start + 52.0), (82.0, start + 172.0), (32.0, start + zone.court_length - 0.5))


def pave_court(court, zone, kit, start):
    width, length = zone.court_width, zone.court_length
    stud(plate(court, "Floor", 0, start + length / 2, width, length, kit.ground, kit.ground_material))
    yard = model(court, "BastionPaving")
    cz = start + 0.55 * length

    def ring(name, r0, r1, colors, offset=0.0, count=None):
        rm = (r0 + r1) / 2
        n = count or max(8, round(math.tau * rm / 12))
        for k in range(n):
            phi = (k + offset) * math.tau / n
            flush(yard, f"{name}{k + 1}", rm * math.sin(phi), cz + rm * math.cos(phi), math.tau * rm / n - 0.45,
                  r1 - r0 - 0.4, colors[k % len(colors)], yaw=math.degrees(phi), y=0.12)

    # The fighting circle inside r 44 stays plain studded slate for the warnings.
    ring("MortarRing", 44.2, 46.0, (MORTAR,), count=28)
    ring("InnerFlag", 46.0, 57.8, kit.slabs)
    ring("OuterFlag", 57.8, 69.8, kit.slabs[1:] + kit.slabs[:1], offset=0.5)
    ring("KerbRing", 69.8, 71.8, (kit.cap,), count=40)
    # Flagstone approaches from the doorway and toward the onward gate.
    for name, z0, z1 in (("EntryWalk", start + 1, cz - 72), ("GateWalk", cz + 72, start + length - 4)):
        rows = max(2, round((z1 - z0) / 7.2))
        pitch = (z1 - z0) / rows
        for r in range(rows):
            widths = (8.0, 8.0, 8.0) if r % 2 == 0 else (4.0, 8.0, 8.0, 4.0)
            x = -12.0
            for c, w in enumerate(widths):
                flush(yard, f"{name}{r + 1}_{c + 1}", x + w / 2, z0 + (r + 0.5) * pitch, w - 0.4, pitch - 0.4,
                      kit.slabs[(r + c) % 4], y=0.12)
                x += w


def court_rim(court, zone, kit, start):
    """Chamfered bastion walls: painted curtain wall on each run, one hull per run."""
    wall = model(court, "BastionWalls")
    cz = start + 0.55 * zone.court_length
    half = _outline(zone, start)
    for side in (-1, 1):
        points = [(side * x, z) for x, z in half]
        for r, (p, q) in enumerate(zip(points, points[1:])):
            dx, dz = q[0] - p[0], q[1] - p[1]
            length = math.hypot(dx, dz)
            tx, tz = dx / length, dz / length
            nx, nz = -tz, tx
            mx, mz = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
            if nx * (0 - mx) + nz * (cz - mz) < 0:
                nx, nz = -nx, -nz
            yaw = facing(nx, nz)
            n = math.ceil(length / 31)
            seg = length / n
            for k in range(n):
                at = (k + 0.5) * seg
                height = 33.5 + 2.5 * ((k + r + (side > 0)) % 3)
                depth = 1.05
                ox = p[0] + tx * at + nx * WALL_FRONT * depth
                oz = p[1] + tz * at + nz * WALL_FRONT * depth
                blender_asset(wall, "BulwarkWallRidge", (ox, 0, oz), yaw, ((seg + 0.8) / 32, height / 32.3, depth))
            run_yaw = math.degrees(math.atan2(tx, tz))
            _hull(wall, f"Rampart{side}_{r + 1}", (mx - nx * 1.6, 30, mz - nz * 1.6), (3.2, 60, length + 1.0), run_yaw)


def cliff_silhouettes(court, zone, kit, start):
    """Bastion towers at the chamfer corners and mid-sides, each carrying a brazier."""
    skyline = model(court, "BastionTowers")
    half = _outline(zone, start)
    stations = (half[1], ((half[1][0] + half[2][0]) / 2, (half[1][1] + half[2][1]) / 2), half[2])
    cz = start + 0.55 * zone.court_length
    for side in (-1, 1):
        for k, (x, z) in enumerate(stations):
            x = side * (x + 7.5)
            yaw = facing(-x, cz - z)
            _tower(skyline, f"BastionTower{side}_{k + 1}", x, z, yaw, 1.2 if k != 1 else 1.32)


def forward_gate(court, zone, kit, z, next_width):
    return painted_gate(court, zone, kit, z, next_width, GATE, ("BulwarkWallRidge",), WALL_FRONT, 12.4, 32.3)


def court_extra(court, zone, kit, start):
    width, length = zone.court_width, zone.court_length
    yard = model(court, "BastionYard")
    cz = start + 0.55 * length
    # Buttress piers ring the yard; each carries an amber sconce facing the centre.
    piers = model(yard, "ButtressPiers")
    for side in (-1, 1):
        for k, theta in enumerate((40, 75, 110, 145)):
            a = math.radians(theta)
            x, z = side * 62 * math.sin(a), cz + 62 * math.cos(a)
            yaw = facing(-x, cz - z)
            group = model(piers, f"Pier{side}_{k + 1}")
            origin = (x, 0, z)
            blender_asset(group, "BulwarkPier", origin, yaw)
            hull(group, "PierCollision", origin, yaw, (6.4, 21.0, 6.4))
            sconce = local(origin, yaw, 1.0, *PIER_SCONCE[:3])
            _coals(group, "SconceCoals", origin, yaw, 1.0, PIER_SCONCE)
            _flame(group, "SconceFlame", sconce, 0.7)
    # Shield racks stand between the piers, braziers flank both doors.
    for side in (-1, 1):
        for k, theta in enumerate((57.5, 92.5, 127.5)):
            a = math.radians(theta)
            x, z = side * 72 * math.sin(a), cz + 72 * math.cos(a)
            _rack(yard, f"ShieldRack{side}_{k + 1}", zone, x, z, facing(-x, cz - z), check=False)
        _brazier(yard, f"DoorBrazier{side}", zone, side * 18.0, start + 14, 1.3, check=False)
        _brazier(yard, f"GateBrazier{side}", zone, side * 33.0, start + length - 14, 1.3, check=False)
        # Banners hang on the long walls between the piers.
        for k, dz in enumerate((-38.0, 0.0, 36.0)):
            _banner(yard, f"WallBanner{side}_{k + 1}", side * 81.95, 11.4, cz + dz, side * 90, 1.15)
        _rubble(yard, f"Rubble{side}", zone, side * 70.0, cz - 30 + side * 8, 1.2, 40 + side * 30, check=False)
