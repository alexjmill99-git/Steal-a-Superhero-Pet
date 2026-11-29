"""Conductor Terrace (zone 7) generator hooks: a storm relay on slate peaks.

Recorded biome, our own art. Fresh 36:58 shows the arrival past winged shields on
short bases, gray studded paving and a lightning pylon; 38:30–38:45 and 39:16–39:30
show cyan-banded columns either side of the fight and a warm closed gate behind the
guardian. Our kit is the painted ConductorPaint family
(tools/blender_conductor_assets.py): slate battlements, storm-dark peaks with pale
strike scars, winged relay shields, brass-insulated conductor masts, a relay crown
landmark, cyan-banded court columns and a warm brass onward gate.

Native parts carry only floors, collision hulls, flush inlays and small emissive
details. Nothing solid or bright stands on the fighting floor (world_fields._clear).
See world_zones/__init__.py for the hook names.
"""

import math

from blender_block_gates import Gate
from blender_conductor_assets import (
    COLUMN_BAND_WIDTH,
    COLUMN_BANDS,
    CROWN_HEIGHT,
    GATE_HEIGHT,
    GATE_OPENING,
    MAST_HEIGHT,
    SHIELD_EMITTER,
)
from build_review_world import disc, model, part, prop
from world_art import blender_asset, sign, stud
from world_courts import CourtKit, bay_heights, hidden_part
from world_fields import _clear, _hull

# Base, shaded wall, sun-facing rock, shelf cap and brass accent. The fighting floor
# stays mid-dark slate so red ground warnings read.
FIELD_COLORS = ("5A626F", "3F4655", "6F7888", "B6BECA", "D7B159")
FIELD_GLOW = "74E8FF"
BATTLEMENT = "ConductorRidge"
COURT_KIT = CourtKit(
    "5A626F",
    "concrete",
    ("6E7684", "757D8B", "6B7381", "727A88"),
    "6F7888",
    "3F4655",
    "B6BECA",
    "D7B159",
    "74E8FF",
    "8F99A9",
    "Bulwark Span",
    42,
)
# The warm brass arch; its register lights glow amber toward Bulwark Span.
GATE = Gate("ConductorGate", GATE_OPENING, GATE_HEIGHT, "6F7888", "414858", "8F98A8", "D7B159", "FFC45E")

CYAN = "74E8FF"
SCREE = "ConductorScreeRidge"
BRASS = "D7B159"
TERRACE = "4F5664"
PEAK_HEIGHT = 60.5


# ── Placement helpers (also used by world_zones/bulwark.py) ─────────────────
def local(origin, yaw, scale, bx, by, bz):
    """World position of a Blender-space point on a mesh placed by blender_asset."""
    s = scale if isinstance(scale, tuple) else (scale, scale, scale)
    lx, ly, lz = -bx * s[0], bz * s[1], by * s[2]
    a = math.radians(yaw)
    c, sn = math.cos(a), math.sin(a)
    return (origin[0] + lx * c + lz * sn, origin[1] + ly, origin[2] - lx * sn + lz * c)


def facing(dx, dz):
    """The yaw that turns a painted mesh's front toward the direction (dx, dz)."""
    return math.degrees(math.atan2(-dx, -dz))


def glow(parent, name, pos, size, color, yaw=0, roll=0, shape="block"):
    item = part(parent, name, pos, size, color, "neon", yaw=yaw, roll=roll, shape=shape, collide=False)
    prop(item.find("Properties"), "bool", "CastShadow", "false")
    return item


def glow_disc(parent, name, pos, diameter, thickness, color):
    item = disc(parent, name, pos[0], pos[1], pos[2], diameter, thickness, color, "neon")
    prop(item.find("Properties"), "bool", "CastShadow", "false")
    return item


def flush(parent, name, x, z, width, depth, color, *, yaw=0, y=0.06, studs=True):
    """A non-colliding inlay laid on the floor; studs keep the foreground repeat."""
    tile = part(parent, name, (x, y - 0.05, z), (width, 0.1, depth), color, yaw=yaw, collide=False)
    prop(tile.find("Properties"), "bool", "CastShadow", "false")
    if studs:
        stud(tile)
    return tile


def hull(parent, name, origin, yaw, size, lift=0.0):
    """An invisible collision box standing on the floor at a placed mesh."""
    return _hull(parent, name, (origin[0], origin[1] + lift + size[1] / 2, origin[2]), size, yaw)


def painted_gate(court, zone, kit, z, next_width, layout, wings, wing_front, wing_depth, wing_height):
    """world_courts.forward_gate with painted wall modules for the flanking wings.

    The pier and lintel hulls, register lights and destination sign keep the shared
    names and positions (EncounterRewards reads PierHull-1 and PierHull1). Each wing
    keeps an invisible collision box of the shared size; a painted module fills it.
    """
    gate = model(court, "ForwardGate")
    blender_asset(gate, layout.mesh, (0, 0, z))
    edge = (max(next_width, zone.court_width) + 8) / 2
    half = layout.opening / 2
    soffit = layout.height - 8
    for side in (-1, 1):
        wing_start = half + 8.7
        span = (edge - wing_start) / 3
        for i, height in enumerate((kit.gate_height * 0.97, kit.gate_height * 1.19, kit.gate_height * 1.48)):
            x = side * (wing_start + (i + 0.5) * span)
            bend = z - (0, 2.6, 6.1)[i]
            depth = (6.4, 10.8, 16.4)[i]
            hidden_part(gate, f"Wing{side}_{i}", (x, height / 2, bend), (span + 0.07, height, depth), True)
            ds = depth / wing_depth
            blender_asset(gate, wings[(i + (side > 0)) % len(wings)], (x, 0, bend - depth / 2 - wing_front * ds), 0,
                          ((span + 0.6) / 32, height / wing_height, ds))
        hidden_part(gate, f"PierHull{side}", (side * (half + 4.5), soffit / 2, z), (9, soffit, 8.3), True)
        for face in (-1, 1):
            for k, h in enumerate((6.5, 13.5, 20.5)):
                x = side * (half + (3.55 if k == 1 else 2.30))
                glow(gate, f"LiveRegister{side}_{face}_{k}", (x, h, z + face * 4.19), (1.18, 1.18, 0.12),
                     layout.register)
    hidden_part(gate, "LintelHull", (0, soffit + 4, z), (layout.opening + 18, 8, 7.25), True)
    sign(gate, "Destination", (0, layout.height - 4.25, z - 4.35), (19.2, 3.3), kit.destination.upper(), "35483D",
         "F0F4E6")
    return gate


# ── Field ───────────────────────────────────────────────────────────────────
def perimeter(field, zone, rng):
    """Slate battlements in front, storm-dark scarred peaks behind, one hull per edge."""
    cliffs = model(field, "SlatePeaks")
    edge = zone.width / 2
    count = math.ceil(zone.length / 43)
    span = zone.length / count
    length_scale = (span + 1.8) / 32
    for side in (-1, 1):
        _hull(cliffs, f"Boundary{side}", (side * (edge + 1), 43, zone.start + zone.length / 2), (2.0, 88, zone.length))
        for i in range(count):
            z = zone.start + (i + 0.5) * span
            group = model(cliffs, f"{'East' if side > 0 else 'West'}Peaks{i + 1:02d}")
            near = rng.uniform(38, 54)
            far = rng.uniform(74, 116)
            recess = rng.uniform(-1.1, 1.6)
            yaw = side * 90
            # Scars belong to the far peaks; about one battlement in four carries one.
            low = SCREE
            high = "ConductorRidge" if (i + (side > 0)) % 4 == 1 else SCREE
            blender_asset(group, low, (side * (edge + 4.0 + recess), 0, z), yaw,
                          (length_scale, near * 0.62 / 32, 1.12))
            blender_asset(group, high, (side * (edge + 10.6 + recess), near * 0.26, z + 0.45),
                          yaw + (180 if i % 4 == 3 else 0), (length_scale, near * 0.74 / 32, 1.22))
            # Alternate bays turn the peak about, so neighbours never repeat a silhouette.
            turn = 180 if (i + (side > 0)) % 2 else 0
            blender_asset(group, "ConductorPeakRidge", (side * (edge + 24.0 + recess), -0.12, z + rng.uniform(-4, 4)),
                          yaw + turn, (length_scale * rng.uniform(0.92, 1.08), far / PEAK_HEIGHT, 1.25),
                          cast_shadow=False)
            if i % 3 == (side > 0):
                # A taller rear spire breaks the skyline every third bay.
                blender_asset(group, "ConductorPeakRidge", (side * (edge + 38.0), -0.12, z + span * 0.3),
                              yaw + 180 - turn, (length_scale * 0.9, far * 1.22 / PEAK_HEIGHT, 1.1),
                              cast_shadow=False)


def _shield(parent, name, zone, x, z, scale, yaw):
    _clear(zone, x, z, 8.2 * scale)
    group = model(parent, name)
    origin = (x, 0, z)
    blender_asset(group, "ConductorRelayShield", origin, yaw, (scale, scale, scale))
    hull(group, "ShieldCollision", origin, yaw, (6.6 * scale, 9.6 * scale, 3.6 * scale))
    ex, ey, ez, ew, eh = SHIELD_EMITTER
    glow(group, "Emitter", local(origin, yaw, scale, ex, ey - 0.05, ez + eh / 2), (ew * scale, eh * scale, 0.12),
         CYAN, yaw=yaw)
    return group


def _mast(parent, name, zone, x, z, height, yaw=0):
    _clear(zone, x, z, 2.6)
    group = model(parent, name)
    s = height / MAST_HEIGHT
    blender_asset(group, "ConductorMast", (x, 0, z), yaw, (s, s, s))
    hull(group, "PlinthCollision", (x, 0, z), yaw, (4.6 * s, 1.8 * s, 4.6 * s))
    hull(group, "MastCollision", (x, 0, z), yaw, (1.4 * s, height * 0.9, 1.4 * s))
    glow(group, "Spark", (x, height + 0.45, z), (0.75, 0.75, 0.75), CYAN, yaw=45, roll=45)
    return group


def _coil(parent, name, zone, x, z, scale=1.0, yaw=0):
    _clear(zone, x, z, 2.7 * scale)
    group = model(parent, name)
    blender_asset(group, "ConductorCoil", (x, 0, z), yaw, (scale, scale, scale))
    hull(group, "CoilCollision", (x, 0, z), yaw, (4.6 * scale, 8.2 * scale, 4.6 * scale))
    glow(group, "DischargeSpark", (x, 8.75 * scale, z), (0.7 * scale, 0.7 * scale, 0.7 * scale), CYAN, yaw=45, roll=45)
    return group


def _cabinet(parent, name, zone, x, z, yaw, scale=1.0):
    _clear(zone, x, z, 3.4 * scale)
    group = model(parent, name)
    origin = (x, 0, z)
    blender_asset(group, "ConductorCabinet", origin, yaw, (scale, scale, scale))
    hull(group, "CabinetCollision", origin, yaw, (6.4 * scale, 5.4 * scale, 3.4 * scale))
    for bx in (-1.38, 1.38):
        glow(group, "StatusLamp", local(origin, yaw, scale, bx, -1.47, 4.42), (0.42, 0.42, 0.1), CYAN, yaw=yaw)
    return group


def _talus(parent, name, zone, x, z, scale, yaw):
    _clear(zone, x, z, 3.7 * scale)
    group = model(parent, name)
    blender_asset(group, "ConductorTalus", (x, 0, z), yaw, (scale, scale, scale))
    hull(group, "TalusCollision", (x, 0, z), yaw, (6.4 * scale, 2.6 * scale, 4.0 * scale))
    return group


def field_kit(field, zone, rng):
    edge = zone.width / 2
    terrace = model(field, "RelayTerrace")
    start, length = zone.start, zone.length

    # Winged relay shields screen the entrance in a staggered rank on each side.
    screen = model(terrace, "EntranceShields")
    for side in (-1, 1):
        # Far enough in to stand in the entry view; wings stay clear of the centre lane.
        for k, (x, dz, scale, turn) in enumerate(((20.2, 42, 1.2, 16), (32, 50, 1.05, 22), (46, 30, 0.95, 30))):
            _shield(screen, f"Shield{side}_{k + 1}", zone, side * x, start + dz, scale, side * turn)

    # Lightning conductors with brass insulators line both edges.
    masts = model(terrace, "LightningConductors")
    for side in (-1, 1):
        for j in range(7):
            x, z = side * (edge - 7.5), start + (j + 0.5) * length / 7 + side * 9
            height = 27 + (j * 5 + (side > 0) * 3) % 10
            _mast(masts, f"Conductor{side}_{j + 1}", zone, x, z, height, yaw=side * 90)
            flush(masts, f"GroundStrap{side}_{j + 1}", side * (edge - 3.6), z, 7.2, 0.7, BRASS, studs=False, y=0.11)

    # Margin furniture between the masts: coils, relay cabinets and split slate.
    gear = model(terrace, "RelayMargins")
    for side in (-1, 1):
        for j in range(6):
            z = start + (j + 1) * length / 7 + side * 9 + rng.uniform(-3, 3)
            x = side * (edge - rng.uniform(16, 19))
            kind = (j + (side > 0)) % 4
            if kind == 0:
                _coil(gear, f"Coil{side}_{j + 1}", zone, x, z, rng.uniform(0.95, 1.15), rng.randrange(0, 90, 15))
            elif kind == 1:
                _cabinet(gear, f"Cabinet{side}_{j + 1}", zone, x, z, side * 90 + rng.uniform(-8, 8))
            elif kind == 2:
                _talus(gear, f"Talus{side}_{j + 1}", zone, x, z, rng.uniform(1.0, 1.35), rng.randrange(360))
            else:
                _coil(gear, f"Coil{side}_{j + 1}", zone, x, z - 3, 0.9, 0)
                _talus(gear, f"Talus{side}_{j + 1}", zone, x - side * 1.5, z + 5, 0.85, rng.randrange(360))

    # The terrace margin: a darker studded border, brass stud dashes and a cyan
    # strip at the wall foot. All of it lies outside the pockets and centre lane.
    inlays = model(terrace, "TerraceInlays")
    for side in (-1, 1):
        x = side * (edge - 12)
        flush(inlays, f"TerraceBorder{side}", x, start + length / 2, 20, length - 2, TERRACE)
        glow(inlays, f"WallFootStrip{side}", (side * (edge - 0.55), 0.22, start + length / 2), (0.6, 0.36, length - 4), CYAN)
        dashes = int(length // 20)
        for d in range(dashes):
            z = start + (d + 0.5) * length / dashes
            flush(inlays, f"BrassDash{side}_{d + 1}", side * (edge - 22.6), z, 1.0, 13, BRASS, y=0.08)

    # Two flush relay terraces cross the field between the pockets, like the Array's
    # ice crossing: mid-dark studded slate with brass edges, nothing emissive.
    for k, dz in enumerate((147.0, 288.0)):
        crossing = model(inlays, f"RelayCrossing{k + 1}")
        z, yaw = start + dz, (-5, 4)[k]
        flush(crossing, "Terrace", 0, z, zone.width - 46, 12, TERRACE, yaw=yaw, y=0.07)
        for edge_side in (-1, 1):
            off = edge_side * 6.4
            a = math.radians(yaw)
            flush(crossing, f"BrassEdge{edge_side}", off * math.sin(a), z + off * math.cos(a), zone.width - 46, 0.8,
                  BRASS, yaw=yaw, y=0.1, studs=False)

    # The relay crown stands near the court end, visible from the entrance.
    crown = model(terrace, "RelayCrown")
    x, z, scale = -(edge - 30), start + length - 26, 1.12
    _clear(zone, x, z, 9.0 * scale)
    origin = (x, 0, z)
    blender_asset(crown, "ConductorCrown", origin, 20, (scale, scale, scale))
    hull(crown, "FootingCollision", origin, 20, (16 * scale, 5 * scale, 16 * scale))
    hull(crown, "LatticeCollision", origin, 20, (8.2 * scale, 36 * scale, 8.2 * scale), lift=5 * scale)
    glow(crown, "CrownSpark", (x, (CROWN_HEIGHT + 0.6) * scale, z), (1.7, 1.7, 1.7), CYAN, yaw=45, roll=45)
    glow_disc(crown, "ArcRing", (x, 47.0 * scale, z), 2.9 * scale, 0.32, CYAN)
    glow_disc(crown, "DeckRing", (x, 24.35 * scale, z), 12.2 * scale, 0.14, "5FD4EA")
    for k in range(8):
        a = k * math.tau / 8
        tall = 9.6 if k % 2 == 0 else 7.2
        tip = local(origin, 20, scale, 6.6 * math.cos(a), 6.6 * math.sin(a), 43.2 + tall)
        glow(crown, f"TineSpark{k + 1}", tip, (0.55, 0.55, 0.55), CYAN, yaw=45, roll=45)

    # Midfield relay posts between the pockets, outside their circles and the lane.
    posts = model(terrace, "MidfieldRelays")
    sites = ((-30, 60), (28, 120), (-26, 170), (34, 192), (-30, 262), (24, 250), (-36, 322), (28, 400), (-58, 118),
             (60, 300))
    for k, (x, dz) in enumerate(sites):
        z = start + dz
        group = model(posts, f"Post{k + 1}")
        side = 1 if x > 0 else -1
        kind = k % 4
        if kind == 0:
            _shield(group, "Shield", zone, x, z, 0.9, facing(-side, -0.4))
            _talus(group, "Talus", zone, x + side * 5.5, z + 4, 0.8, 40 * k)
        elif kind == 1:
            _coil(group, "Coil", zone, x, z - 3, 1.0, 15 * k)
            _cabinet(group, "Cabinet", zone, x + side * 4.5, z + 3.5, facing(-side, 0.2))
        elif kind == 2:
            _mast(group, "Mast", zone, x, z, 20 + k % 3 * 2, yaw=30 * k)
            _talus(group, "Talus", zone, x - side * 4.2, z + 3.6, 0.9, 70 * k)
        else:
            _coil(group, "CoilA", zone, x - 2.6, z, 0.9, 0)
            _coil(group, "CoilB", zone, x + 2.6, z + 2.0, 1.1, 45)

    # Two coils flank the court doorway.
    door = model(terrace, "DoorwayCoils")
    for side in (-1, 1):
        _coil(door, f"DoorCoil{side}", zone, side * 18.5, start + length - 7.5, 1.05, 0)


def islands(field, zone, rng):
    """A relay pad across from each pocket fills the far side of the floor."""
    group = model(field, "RelayPads")
    for i, (px, dz) in enumerate(zone.pockets, 1):
        side = -1 if px > 0 else 1
        x, z = side * 74, zone.start + dz + (i - 2) * 6
        _clear(zone, x, z, 11)
        pad = model(group, f"Pad{i}")
        flush(pad, "Apron", x, z, 16, 20, TERRACE, yaw=side * 6)
        flush(pad, "BrassEdge", x - side * 8.2, z, 0.7, 20, BRASS, yaw=side * 6, y=0.09, studs=False)
        _coil(pad, "Coil", zone, x + side * 3, z - 4.5, 1.1 - 0.05 * i, 0)
        _cabinet(pad, "Cabinet", zone, x - side * 3.4, z + 5, side * 90 + 8 * i)
        _talus(pad, "Talus", zone, x + side * 4.2, z + 6.5, 0.8, 70 * i)


# ── Court ───────────────────────────────────────────────────────────────────
def _column(parent, name, x, z, scale=1.0):
    group = model(parent, name)
    blender_asset(group, "ConductorColumn", (x, 0, z), 0, (scale, scale, scale))
    hull(group, "PlinthCollision", (x, 0, z), 0, (7.0 * scale, 2.2 * scale, 7.0 * scale))
    hull(group, "ShaftCollision", (x, 0, z), 0, (4.8 * scale, 24 * scale, 4.8 * scale), lift=2.2 * scale)
    for k, (bz, bh) in enumerate(COLUMN_BANDS):
        glow(group, f"CyanBand{k + 1}", (x, (bz + bh / 2) * scale, z),
             (COLUMN_BAND_WIDTH * scale, (bh - 0.18) * scale, COLUMN_BAND_WIDTH * scale), CYAN)
    return group


def court_rim(court, zone, kit, start):
    width, length = zone.court_width, zone.court_length
    wall = model(court, "TerracedRim")
    bays = max(3, math.ceil(length / 32))
    pitch = length / bays
    for side in (-1, 1):
        for j in range(bays):
            z = start + (j + 0.5) * pitch
            low, high, back = bay_heights(j, side)
            x = side * (width / 2 + 3.1)
            # The nearest retaining course is the only wall that collides; it is an invisible
            # hull behind the painted near battlement, whose face stands on the floor edge.
            retaining = part(wall, f"LowerGallery{side}_{j}", (x, low / 2 - 0.3, z), (6.2, low + 0.6, pitch + 0.06),
                             kit.stone)
            prop(retaining.find("Properties"), "float", "Transparency", 1)
            prop(retaining.find("Properties"), "bool", "CastShadow", "false")
            near = SCREE
            blender_asset(wall, near, (side * (width / 2 + 7.0), 0, z), side * 90 + (180 if j % 3 == 2 else 0),
                          ((pitch + 0.8) / 32, low / 32, 1.0))
            blender_asset(wall, "ConductorRidge" if (j + (side > 0)) % 4 == 1 else SCREE,
                          (side * (width / 2 + 16.5), 0, z + 0.5), side * 90, ((pitch + 0.6) / 32, high / 32, 1.12))
            turn = 180 if (j + (side > 0)) % 2 else 0
            blender_asset(wall, "ConductorPeakRidge", (side * (width / 2 + 33), -0.12, z + (j % 2) * 3),
                          side * 90 + turn, ((pitch + 2) / 32, (back + 18) / PEAK_HEIGHT, 1.18), cast_shadow=False)
        # Cyan-banded columns stand either side of the fight.
        for station, frac in enumerate((0.24, 0.50 + side * 0.04, 0.76)):
            x = width / 2 - 6.3 if station == 1 else width * 0.36
            _column(wall, f"BandedColumn{station + 1}_{side}", side * x, start + length * frac,
                    1.08 if station == 1 else 1.0)


def cliff_silhouettes(court, zone, kit, start):
    edge, length = zone.court_width / 2, zone.court_length
    skyline = model(court, "OuterSkyline")
    for i, (side, frac, height) in enumerate(((-1, 0.18, 104), (1, 0.30, 118), (-1, 0.62, 128), (1, 0.80, 112),
                                              (-1, 0.94, 96), (1, 0.98, 90))):
        x = side * (edge + 48 + (i % 3) * 5)
        blender_asset(skyline, "ConductorPeakRidge", (x, -0.12, start + length * frac), side * 90 + 180 * (i % 2),
                      (1.25, height / PEAK_HEIGHT, 1.3), cast_shadow=False)
    # Relay masts crown the rim battlements; their sparks read against the peaks.
    bays = max(3, math.ceil(length / 32))
    for i, (side, j) in enumerate(((-1, 1), (1, 2), (-1, 4), (1, 5))):
        # Stand on the battlement's tallest mass, 2.7 studs behind its origin.
        top = bay_heights(j, side)[1] * 31.55 / 32 - 0.4
        z = start + (j + 0.5) * length / bays + 0.6
        x = side * (edge + 17.0)
        blender_asset(skyline, "ConductorMast", (x, top, z), side * 90, (0.8, 0.8, 0.8))
        glow(skyline, f"RimSpark{i + 1}", (x, top + MAST_HEIGHT * 0.8 + 0.4, z), (0.9, 0.9, 0.9), CYAN,
             yaw=45, roll=45)


def forward_gate(court, zone, kit, z, next_width):
    return painted_gate(court, zone, kit, z, next_width, GATE, (SCREE,), -7.0,
                        14.4, 32)


def court_extra(court, zone, kit, start):
    width, length = zone.court_width, zone.court_length
    relay = model(court, "RelayCourt")
    pad_depth = length * 0.78
    pad_z = start + length * 0.535
    for side in (-1, 1):
        # Brass inlay frames the paving pad; a cyan strip runs along the gallery foot.
        flush(relay, f"BrassFrame{side}", side * (width * 0.37 + 1.6), pad_z, 0.9, pad_depth - 6, BRASS, y=0.13,
              studs=False)
        glow(relay, f"GalleryFootStrip{side}", (side * (width / 2 - 0.5), 0.24, start + length / 2),
             (0.6, 0.4, length - 8), CYAN)
        # Relay shields guard the court doorway; coils flank the onward gate.
        group = model(relay, f"DoorShield{side}")
        origin = (side * 30, 0, start + 15)
        yaw = side * 20
        blender_asset(group, "ConductorRelayShield", origin, yaw, (1.1, 1.1, 1.1))
        hull(group, "ShieldCollision", origin, yaw, (7.3, 10.5, 4.0))
        ex, ey, ez, ew, eh = SHIELD_EMITTER
        glow(group, "Emitter", local(origin, yaw, 1.1, ex, ey - 0.05, ez + eh / 2), (ew * 1.1, eh * 1.1, 0.12), CYAN,
             yaw=yaw)
        coil = model(relay, f"GateCoil{side}")
        cx, cz = side * 33, start + length - 11
        blender_asset(coil, "ConductorCoil", (cx, 0, cz), 0, (1.2, 1.2, 1.2))
        hull(coil, "CoilCollision", (cx, 0, cz), 0, (5.4, 9.8, 5.4))
        glow(coil, "DischargeSpark", (cx, 8.75 * 1.2, cz), (0.85, 0.85, 0.85), CYAN, yaw=45, roll=45)
        for k, (mz, height) in enumerate(((start + 14, 30), (start + length - 18, 34))):
            mast = model(relay, f"CornerMast{side}_{k + 1}")
            mx = side * (width / 2 - 8)
            s = height / MAST_HEIGHT
            blender_asset(mast, "ConductorMast", (mx, 0, mz), side * 90, (s, s, s))
            hull(mast, "PlinthCollision", (mx, 0, mz), 0, (4.6 * s, 1.8 * s, 4.6 * s))
            hull(mast, "MastCollision", (mx, 0, mz), 0, (1.4 * s, height * 0.9, 1.4 * s))
            glow(mast, "Spark", (mx, height + 0.45, mz), (0.75, 0.75, 0.75), CYAN, yaw=45, roll=45)
