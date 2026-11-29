"""Meridian Reach (zone 9) generator hooks. See world_zones/__init__.py for the names a zone module may define.

An authored design (no footage), per reference-analysis/build/production/world-one-zones-5-10-design.md:
a twilight observatory plateau above the clouds. Indigo-violet mesas with pale
lavender caps step back from both edges, luminous amethyst crystal grows on their
ledges, brass armillaries and telescope domes stand on side terraces, star-chart
rings are inlaid only at the floor margins, and floating shard rocks drift in the
far silhouette. The brass orrery tower near the court end is the landmark; its
three rings are separate MeshParts named OrreryRingInner/Middle/Outer (model
OrreryRings) with a SpinDegreesPerSecond attribute, so a client script can turn
each one about its own CFrame.UpVector. The circular observatory court has a
brass meridian strip at its margins, a ring of crystal pylons and armillaries on
pedestals, and an observatory gate that frames Seal Spire beyond.

Painted meshes come from tools/blender_meridian_assets.py (family MeridianPaint).
The generic placement helpers below are shared with world_zones/seal.py.
"""

import math

from blender_block_gates import Gate
from build_review_world import attributes, disc, model, number, part, plate, prop
from world_art import blender_asset, sign, stud
from world_courts import CourtKit, floor_slab, hidden_part
from world_fields import _brick, _clear, _hull, _mark, _oval

# ── Palette (brief: floor 696C7B, mesa 4E4D5F, lavender cap C8C5DA, brass C9A35A, crystal B9A6FF) ──
FLOOR, MESA, MESA_MID, MESA_DEEP = "696C7B", "4E4D5F", "5E5B74", "45445A"
CAP, CAP_TOP, BRASS, BRASS_DARK = "C8C5DA", "D7D4E8", "C9A35A", "94753C"
CRYSTAL, STARLIGHT, CHART_INK = "B9A6FF", "E6E2F4", "5A5872"

FIELD_COLORS = (FLOOR, MESA, MESA_MID, CAP, BRASS)
FIELD_GLOW = CRYSTAL
COURT_KIT = CourtKit(
    "62657A",
    "concrete",
    ("777A8D", "7D8093", "74778A", "7A7D90"),
    MESA_MID,
    MESA_DEEP,
    CAP,
    BRASS,
    CRYSTAL,
    "8C88AD",
    "Seal Spire",
    44,
)
# Same 28.8-stud opening and pier layout as every other forward gate.
GATE = Gate("MeridianObservatoryGate", 28.8, 60, MESA, MESA_DEEP, MESA_MID, CAP, CRYSTAL)

# Blender-space landmarks inside the painted meshes (studs, before placement scale).
RIDGE_NEAR_SHELF = (-8.6, -4.8, 11.6)    # MeridianMesaRidge: low west ledge top
RIDGE_LOW_STEP = (8.4, -4.4, 16.6)       # MeridianMesaRidge: east step top
ORRERY_HUB = 50.2                        # MeridianOrreryTower: centre of the gold sun
PYLON_FOOT = 6.8                         # MeridianCourtPylon footprint


# ── Generic placement helpers (also used by seal.py) ────────────────────────


def local_point(origin, yaw, scale, bx, by, bz):
    """World position of a Blender-space point on a mesh placed by blender_asset."""
    sx, sy, sz = scale
    rx, ry, rz = -bx * sx, bz * sy, by * sz
    a = math.radians(yaw)
    c, s = math.cos(a), math.sin(a)
    return (origin[0] + rx * c + rz * s, origin[1] + ry, origin[2] - rx * s + rz * c)


def _matmul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def turn(item, pitch=0.0, roll=0.0):
    """Tilt a placed part about its own centre: world X by pitch, then world Z by roll."""
    frame = item.find("Properties").find("CoordinateFrame")
    current = [[float(frame.find(f"R{i}{j}").text) for j in range(3)] for i in range(3)]
    p, r = math.radians(pitch), math.radians(roll)
    rx = [[1, 0, 0], [0, math.cos(p), -math.sin(p)], [0, math.sin(p), math.cos(p)]]
    rz = [[math.cos(r), -math.sin(r), 0], [math.sin(r), math.cos(r), 0], [0, 0, 1]]
    result = _matmul(_matmul(rz, rx), current)
    for i in range(3):
        for j in range(3):
            frame.find(f"R{i}{j}").text = number(result[i][j])
    return item


def set_props(item, **values):
    """Add or replace simple Part properties: Transparency, CastShadow, CanQuery."""
    props = item.find("Properties")
    for key, value in values.items():
        tag = "bool" if isinstance(value, bool) else "float"
        existing = props.find(f"{tag}[@name='{key}']")
        text = str(value).lower() if isinstance(value, bool) else str(value)
        if existing is None:
            prop(props, tag, key, text)
        else:
            existing.text = text
    return item


def glow(parent, name, pos, size, color, **kwargs):
    """A small emissive detail: neon, non-colliding, no shadow."""
    item = part(parent, name, pos, size, color, "neon", collide=False, **kwargs)
    return set_props(item, CastShadow=False)


def flush_ring(parent, name, cx, cz, radius, width, color, segments, top=0.085, start=0.0, sweep=360.0,
               studs=False, material="smooth"):
    """A flat ring of tangent tiles. Adjacent tiles share one colour, so their overlaps cannot flicker."""
    step = sweep / segments
    length = 2 * (radius + width / 2) * math.tan(math.radians(step) / 2) + 0.05
    tiles = []
    for k in range(segments):
        theta = start + step * (k + 0.5) if sweep < 360 else start + step * k
        a = math.radians(theta)
        tile = part(
            parent,
            f"{name}{k + 1}",
            (cx + radius * math.sin(a), top - 0.1, cz + radius * math.cos(a)),
            (length, 0.2, width),
            color,
            material,
            yaw=theta,
            collide=False,
        )
        set_props(tile, CastShadow=False)
        if studs:
            stud(tile)
        tiles.append(tile)
    return tiles


def radial_bar(parent, name, cx, cz, theta, r0, r1, width, color, top=0.1, material="smooth"):
    a = math.radians(theta)
    rm = (r0 + r1) / 2
    bar = part(parent, name, (cx + rm * math.sin(a), top - 0.1, cz + rm * math.cos(a)), (width, 0.2, r1 - r0),
               color, material, yaw=theta, collide=False)
    return set_props(bar, CastShadow=False)


def polar(cz, r, theta):
    a = math.radians(theta)
    return r * math.sin(a), cz + r * math.cos(a)


def circle_paving(parent, cz, radius, slabs, joint, pitch=12.6):
    """Studded square flags clipped inside a circle over a dark joint bed."""
    disc(parent, "JointBed", 0, 0.035, cz, 2 * radius + 8, 0.04, joint)
    n = int(radius // pitch) + 1
    count = 0
    for row in range(-n, n + 1):
        shift = pitch / 2 if row % 2 else 0
        for col in range(-n - 1, n + 1):
            x, z = col * pitch + shift, cz + row * pitch
            if math.hypot(abs(x) + pitch / 2, abs(z - cz) + pitch / 2) > radius:
                continue
            color = slabs[(row * 7 + col * 3 + row // 2) % len(slabs)]
            stud(floor_slab(parent, f"Flag{row + n + 1}_{col + n + 2}", x, z, pitch - 0.12, pitch - 0.12, color))
            count += 1
    return count


def hull_box(parent, name, pos, size, yaw=0):
    return _hull(parent, name, pos, size, yaw)


# ── Meridian pieces ─────────────────────────────────────────────────────────


def _star_chart(parent, name, zone, x, z, radius, salt):
    """A flush star chart: brass ring, lavender inner ring, ticks and one constellation."""
    _clear(zone, x, z, radius)
    chart = model(parent, name)
    flush_ring(chart, "OuterRing", x, z, radius, 0.9, BRASS, 18, top=0.075, material="metal")
    flush_ring(chart, "InnerRing", x, z, radius * 0.62, 0.5, CAP, 12, top=0.08)
    for k in range(8):
        radial_bar(chart, f"Tick{k + 1}", x, z, 45 * k + 22.5, radius * 0.62 + 0.6, radius - 0.7,
                   0.36 if k % 2 else 0.6, BRASS, top=0.072, material="metal")
    stars = [
        (math.cos(salt + k * 1.3) * radius * 0.42 * (0.55 + 0.45 * ((k * 7 + salt) % 3) / 2),
         math.sin(salt + k * 1.3) * radius * 0.42 * (0.55 + 0.45 * ((k * 5 + salt) % 3) / 2))
        for k in range(5)
    ]
    for k, ((ax, az), (bx, bz)) in enumerate(zip(stars, stars[1:])):
        dx, dz = bx - ax, bz - az
        _mark(chart, f"Line{k + 1}", x + (ax + bx) / 2, z + (az + bz) / 2, 0.22, math.hypot(dx, dz), CHART_INK,
              yaw=math.degrees(math.atan2(dx, dz)), y=0.06)
    for k, (sx, sz) in enumerate(stars):
        size = 1.2 if k in (0, 3) else 0.8
        _mark(chart, f"Star{k + 1}", x + sx, z + sz, size, size, STARLIGHT, yaw=45, y=0.068)


def _side_terrace(parent, name, zone, side, z, length, asset, scale):
    """A raised lavender-coped terrace against the mesa wall, carrying one instrument."""
    edge = zone.width / 2
    depth = 15.0
    x = side * (edge - depth / 2 - 0.5)
    _clear(zone, x - side * 3, z, length / 2 + 2)
    terrace = model(parent, name)
    _brick(terrace, "Terrace", (x, 1.7, z), (depth, 3.4, length), MESA_MID)
    stud(part(terrace, "Coping", (x, 3.65, z), (depth + 0.6, 0.5, length + 0.6), CAP))
    part(terrace, "BrassNosing", (x - side * (depth / 2 + 0.33), 3.55, z), (0.24, 0.42, length + 0.6), BRASS, "metal",
         collide=False)
    for k, (dx, h) in enumerate(((1.25, 1.15), (0.0, 2.3))):
        step_x = x - side * (depth / 2 + 1.25 + dx)
        _brick(terrace, f"Step{k + 1}", (step_x, h / 2, z), (2.5, h, 9.0), (MESA, MESA_DEEP)[k])
    blender_asset(terrace, asset, (x + side * 0.8, 3.9, z), side * 90, (scale, scale, scale))
    return terrace


def _crystal(parent, zone, x, z, asset, scale, yaw, check=True):
    if check:
        _clear(zone, x, z, 3.6 * scale)
    blender_asset(parent, asset, (x, 0, z), yaw, (scale, scale, scale))
    if asset == "MeridianAmethystSpire":
        _hull(parent, "CrystalCollision", (x, 5 * scale, z), (3.6 * scale, 10 * scale, 3.6 * scale), yaw)


def perimeter(field, zone, rng):
    """Collision hulls plus four receding mesa courses per bay, crystals on the low ledges."""
    cliffs = model(field, "Escarpments")
    edge = zone.width / 2
    count = math.ceil(zone.length / 43)
    span = zone.length / count
    ledges = model(field, "LedgeCrystals")
    for side in (-1, 1):
        _hull(cliffs, f"Boundary{side}", (side * (edge + 1), 43, zone.start + zone.length / 2), (2.0, 88, zone.length))
        for i in range(count):
            z = zone.start + (i + 0.5) * span
            group = model(cliffs, f"{'East' if side > 0 else 'West'}Mesa{i + 1:02d}")
            yaw = side * 90
            length_scale = (span + 1.8) / 32
            recess = rng.uniform(-1.0, 1.6)
            h1, h2, h3, h4 = rng.uniform(17, 24), rng.uniform(34, 46), rng.uniform(50, 64), rng.uniform(42, 56)
            courses = (
                (3.6, 0.0, h1, 0.0, 1.0, True),
                (12.0, 0.0, h2, 0.5, 1.12, True),
                (21.5, -0.1, h3, 1.0, 1.22, False),
                (29.5, h3 * 0.36, h4, 0.4, 1.12, False),
            )
            placed = []
            for k, (inset, base, height, offset, depth_scale, shadow) in enumerate(courses):
                origin = (side * (edge + inset + recess), base, z + offset)
                scale = (length_scale, height / 32, depth_scale)
                if k == 3 and i % 3 == (1 if side > 0 else 2):
                    # A free-standing butte breaks the long skyline every third bay.
                    butte = (1.35, (height + base + 8) / 54.8, 1.3)
                    blender_asset(group, "MeridianButteRidge", (side * (edge + inset + 6 + recess), 0, z + offset),
                                  yaw + 90 * (i % 2), butte, cast_shadow=False)
                    continue
                blender_asset(group, "MeridianMesaRidge", origin, yaw, scale, cast_shadow=shadow)
                placed.append((origin, scale))
            # Luminous crystal on the near ledges, alternating shelf and step.
            origin, scale = placed[0]
            spot = RIDGE_NEAR_SHELF if i % 2 == 0 else RIDGE_LOW_STEP
            bx = spot[0] + rng.uniform(-2.5, 2.5)
            at = local_point(origin, yaw, scale, bx, spot[1], spot[2])
            size = rng.uniform(0.95, 1.35)
            blender_asset(ledges, "MeridianAmethystCluster", at, rng.randrange(360), (size, size, size), cast_shadow=False)
            if i % 3 == 1:
                origin, scale = placed[1]
                at = local_point(origin, yaw, scale, RIDGE_NEAR_SHELF[0] + 2, RIDGE_NEAR_SHELF[1], RIDGE_NEAR_SHELF[2])
                size = rng.uniform(1.1, 1.5)
                blender_asset(ledges, "MeridianAmethystSpire", at, rng.randrange(360), (size, size, size), cast_shadow=False)
    shards = model(field, "FloatingShards")
    for side in (-1, 1):
        for j in range(6):
            x = side * rng.uniform(150, 215)
            z = zone.start + (j + 0.5) * zone.length / 6 + rng.uniform(-22, 22)
            size = rng.uniform(0.9, 2.0)
            blender_asset(shards, "MeridianShardRock", (x, rng.uniform(62, 112), z), rng.randrange(360),
                          (size, size, size), cast_shadow=False)


def field_kit(field, zone, rng):
    obs = model(field, "Observatory")
    edge, start, length = zone.width / 2, zone.start, zone.length
    # Bulwark's portcullis frames these violet spires on arrival.
    arrival = model(obs, "ArrivalCrystals")
    for x, dz, asset, size, yaw in (
        (-24, 15, "MeridianAmethystSpire", 1.15, 20),
        (26, 11, "MeridianAmethystSpire", 0.95, -35),
        (-36, 7, "MeridianAmethystCluster", 1.3, 60),
        (37, 21, "MeridianAmethystCluster", 1.05, -10),
        (-31, 26, "MeridianAmethystCluster", 0.8, 140),
    ):
        _crystal(arrival, zone, x, start + dz, asset, size, yaw)
    charts = model(obs, "StarCharts")
    for k, (side, dz) in enumerate(((1, 25), (1, 175), (1, 330), (-1, 20), (-1, 240), (-1, 410))):
        _star_chart(charts, f"Chart{k + 1}", zone, side * (edge - 26), start + dz, 14, k * 1.7 + 0.4)
    terraces = model(obs, "SideTerraces")
    for k, (side, dz, asset, size) in enumerate(
        (
            (1, 120, "MeridianTelescopeDome", 1.2),
            (1, 280, "MeridianArmillary", 1.35),
            (-1, 150, "MeridianArmillary", 1.35),
            (-1, 305, "MeridianTelescopeDome", 1.2),
            (1, 60, "MeridianArmillary", 1.2),
        )
    ):
        _side_terrace(terraces, f"Terrace{k + 1}", zone, side, start + dz, 26, asset, size)
    # Crystal growth at the foot of the mesas, away from the terraces and charts.
    foot = model(obs, "FootCrystals")
    busy = {1: (25, 60, 120, 175, 280, 330, 398), -1: (20, 150, 240, 305, 410)}
    for side in (-1, 1):
        dz = 40.0 + (side + 1) * 6
        k = 0
        while dz < length - 25:
            if all(abs(dz - b) > 22 for b in busy[side]):
                asset = "MeridianAmethystSpire" if k % 3 == 1 else "MeridianAmethystCluster"
                size = rng.uniform(0.85, 1.35)
                _crystal(foot, zone, side * (edge - 6.5 - rng.uniform(0, 3)), start + dz, asset, size, rng.randrange(360))
                k += 1
            dz += rng.uniform(24, 36)
    # The landmark: a brass orrery tower whose three rings can turn on the client.
    orrery = model(obs, "OrreryTower")
    x, z, scale = 88.0, start + length - 34, 1.15
    _clear(zone, x, z, 10.4)
    blender_asset(orrery, "MeridianOrreryTower", (x, 0, z), -90, (scale, scale, scale))
    _hull(orrery, "TowerCollision", (x, 20, z), (12, 40, 12))
    rings = model(orrery, "OrreryRings")
    hub = (x, ORRERY_HUB * scale, z)
    for name, size, pitch, roll, yaw, rate in (
        ("OrreryRingInner", 0.78, 16, 0, 0, 9.0),
        ("OrreryRingMiddle", 1.2, -9, 21, 40, -6.0),
        ("OrreryRingOuter", 1.62, 25, -12, 75, 4.0),
    ):
        ring = blender_asset(rings, "MeridianOrreryRing", hub, yaw, (size, size, size), name=name, cast_shadow=False)
        turn(ring, pitch, roll)
        attributes(ring, {"OrreryRing": True, "SpinDegreesPerSecond": rate})


def islands(field, zone, rng):
    """One instrument group across from each pocket, on the far side of the floor."""
    group = model(field, "FarSideGroups")
    for i, (px, dz) in enumerate(zone.pockets, 1):
        side = -1 if px > 0 else 1
        x, z = side * 74, zone.start + dz + (i - 2) * 6
        _clear(zone, x, z, 11)
        island = model(group, f"Group{i}")
        _oval(island, "Apron", x, z, 20, 22, "626579", yaw=side * 8)
        if i == 2:
            # Armillary on a studded dais inside a flush brass ring.
            _brick(island, "Dais", (x, 0.6, z), (9.5, 1.2, 9.5), MESA_MID)
            stud(part(island, "DaisCoping", (x, 1.35, z), (10.1, 0.3, 10.1), CAP))
            blender_asset(island, "MeridianArmillary", (x, 1.5, z), side * 90, (1.25, 1.25, 1.25))
            flush_ring(island, "DaisRing", x, z, 8.6, 0.6, BRASS, 16, top=0.075, material="metal")
            for k, (ox, oz) in enumerate(((-6.5, -5.5), (6.0, 6.5), (-5.0, 7.0))):
                blender_asset(island, "MeridianAmethystCluster", (x + ox, 0, z + oz), 70 * k, (0.75, 0.75, 0.75))
        else:
            spire = (1.3, 1.1)[i // 3]
            blender_asset(island, "MeridianAmethystSpire", (x + side * 2, 0, z - 2), 30 * i, (spire, spire, spire))
            _hull(island, "CrystalCollision", (x + side * 2, 6, z - 2), (4.4, 12, 4.4))
            blender_asset(island, "MeridianAmethystCluster", (x - side * 4, 0, z + 5), 80 * i, (1.1, 1.1, 1.1))
            blender_asset(island, "MeridianAmethystCluster", (x + side * 5, 0, z + 6.5), 140 + 20 * i, (0.8, 0.8, 0.8))
            if i == 3:
                # A fallen star shard half-buried beside the outcrop.
                shard = blender_asset(island, "MeridianShardRock", (x - side * 4.5, 7.2, z - 6.5), 35, (0.7, 0.7, 0.7))
                turn(shard, 18, side * 24)


def entrance(field, zone):
    """Field-to-court approach: mesa returns fold the canyon to a 22-stud doorway with crystal lamps."""
    wings = model(field, "CourtApproach")
    finish = zone.start + zone.length
    span = (zone.width + 12) / 2 - 11
    for side in (-1, 1):
        x = side * (11 + span / 2)
        return_width = zone.width / 2 + 9 - 11.35
        returns = math.ceil(return_width / 35)
        width = return_width / returns
        for i in range(returns):
            progress = i / max(1, returns - 1)
            height = 22 + 30 * progress + (3 if side == 1 else 0)
            x_return = side * (11.35 + (i + 0.5) * width)
            blender_asset(wings, "MeridianMesaRidge", (x_return, -0.03, finish - 1.2 + progress * 2.1), 0,
                          ((width + 0.1) / 32.6, height / 32, 0.64 + progress * 0.27))
        _brick(wings, f"ScreenWall{side}", (x, 5, finish - 0.8), (span, 10, 3.4), MESA_MID)
        _brick(wings, f"WallCoping{side}", (x + side * 0.25, 10.15, finish - 0.8), (span - 0.5, 1.1, 3.9), CAP,
               collide=False)
        _brick(wings, f"Jamb{side}", (side * 13.3, 7, finish - 1.4), (4.6, 14, 5.6), MESA_DEEP)
        part(wings, f"BrassBand{side}", (side * 13.3, 10.6, finish - 1.4), (4.9, 0.7, 5.9), BRASS, "metal", collide=False)
        stud(part(wings, f"Shoulder{side}", (side * 14.6, 14, finish - 1.4), (7, 1.5, 6), CAP))
        blender_asset(wings, "MeridianAmethystCluster", (side * 14.6, 14.75, finish - 1.4), 40 * side, (0.85, 0.85, 0.85))
        for j in range(1, 4):
            px = 11 + j * span / 4
            part(wings, f"Abutment{side}_{j}", (side * px, 5.5, finish - 1.5), (2.6, 11, 5), MESA_DEEP, collide=False)


# ── Court ───────────────────────────────────────────────────────────────────

PLATFORM_RADIUS = 70.0


def pave_court(court, zone, kit, start):
    width, length = zone.court_width, zone.court_length
    stud(plate(court, "Floor", 0, start + length / 2, width, length, kit.ground, kit.ground_material))
    cz = start + 0.55 * length
    platform = model(court, "ObservatoryPlatform")
    circle_paving(platform, cz, 61.0, kit.slabs, kit.shadow)
    # The margin band hides the clipped flags; the meridian strip and ticks stay outside every warning.
    for tile in flush_ring(platform, "MarginBand", 0, cz, 60.0, 12.4, "6C6A84", 44, top=0.14):
        stud(tile)
    flush_ring(platform, "MeridianStrip", 0, cz, 66.7, 1.1, BRASS, 48, top=0.18, material="metal")
    for tile in flush_ring(platform, "OuterBand", 0, cz, 69.1, 3.8, CAP, 48, top=0.14):
        stud(tile)
    for k in range(24):
        theta = 15 * k
        if theta % 90 == 0:
            radial_bar(platform, f"Meridian{k // 6 + 1}", 0, cz, theta, 54.5, 66.2, 1.1, BRASS, top=0.18, material="metal")
            x, z = polar(cz, 60.0, theta)
            _mark(platform, f"CardinalStar{k // 6 + 1}", x, z, 3.0, 3.0, STARLIGHT, yaw=theta + 45, y=0.19)
        else:
            radial_bar(platform, f"Degree{k + 1}", 0, cz, theta, 57.0, 63.5, 0.45 if k % 2 else 0.7, BRASS, top=0.18,
                       material="metal")
    # Processional strip from the doorway to the platform.
    approach = model(court, "Processional")
    end = cz - PLATFORM_RADIUS - 0.5
    rows = 4
    pitch = (end - start) / rows
    for row in range(rows):
        z = start + (row + 0.5) * pitch
        for col, x in enumerate((-5.6, 5.6)):
            stud(floor_slab(approach, f"Flag{row + 1}_{col + 1}", x, z, 11.08, pitch - 0.12, kit.slabs[(row + col) % 4]))
        for side in (-1, 1):
            floor_slab(approach, f"Edge{row + 1}_{side}", side * 11.7, z, 1.0, pitch - 0.1, CAP, 0.12)
    floor_slab(approach, "JointBed", 0, (start + end) / 2, 22.6, end - start, kit.shadow, 0.055)


def _bay_heights(j, side):
    low = 19 + (j * 5 + side * 3) % 7
    high = low + 17 + (j * 7 + side) % 9
    back = high + 12 + (j * 3 + side * 2) % 12
    return low, high, back


def court_rim(court, zone, kit, start):
    width, length = zone.court_width, zone.court_length
    half = width / 2
    wall = model(court, "MesaRim")
    bays = max(3, math.ceil(length / 32))
    pitch = length / bays
    for side in (-1, 1):
        hidden_part(wall, f"RimHull{side}", (side * (half + 1.5), 32, start + length / 2), (3, 64, length), True)
        for j in range(bays):
            z = start + (j + 0.5) * pitch
            low, high, back = _bay_heights(j, side)
            x = side * (half + 3.1)
            bastion = (side > 0 and j == 2) or (side < 0 and j == 4)
            if bastion:
                # An observation bastion carries a telescope dome above the rim.
                bx = side * (half + 8.2)
                block = part(wall, f"Bastion{side}_{j}", (bx, low / 2, z), (16.4, low, pitch + 0.06), MESA, collide=False)
                stud(block, ("Left" if side > 0 else "Right", "Front", "Back"))
                stud(part(wall, f"BastionCap{side}_{j}", (bx, low + 0.55, z), (17.2, 1.1, pitch + 0.6), CAP, collide=False))
                blender_asset(wall, "MeridianTelescopeDome", (bx, low + 1.1, z), side * 90, (1.12, 1.12, 1.12))
            else:
                gallery = part(wall, f"Gallery{side}_{j}", (x, low / 2 - 0.3, z), (6.2, low + 0.6, pitch + 0.06),
                               (MESA, MESA_MID)[j % 2], collide=False)
                stud(gallery, ("Left" if side > 0 else "Right",))
                stud(part(wall, f"GalleryCap{side}_{j}", (x, low + 0.57, z), (7.28, 1.14, pitch + 0.16), CAP, collide=False))
                rib = part(wall, f"Rib{side}_{j}", (x - side * 3.25, low * 0.4, z - pitch * 0.29), (4.2, low * 0.8, 4.85),
                           MESA_DEEP, collide=False)
                stud(rib, ("Top", "Left", "Right", "Front"))
                part(wall, f"RibBand{side}_{j}", (x - side * 3.25, low * 0.8 + 0.3, z - pitch * 0.29), (4.6, 0.6, 5.2),
                     BRASS, "metal", collide=False)
            if not bastion:
                blender_asset(wall, "MeridianMesaRidge", (side * (half + 15.0), 0, z), side * 90,
                              ((pitch + 0.6) / 32, high / 32, 1.12))
            if j % 2 == (0 if side > 0 else 1):
                blender_asset(wall, "MeridianButteRidge", (side * (half + 33), 0, z + 4), 90 * j,
                              (1.3, back / 54.8, 1.2), cast_shadow=False)
            else:
                blender_asset(wall, "MeridianMesaRidge", (side * (half + 31), high * 0.3, z), side * 90,
                              ((pitch + 1.4) / 32, (back - high * 0.3) / 32, 1.2), cast_shadow=False)


def cliff_silhouettes(court, zone, kit, start):
    """Floating shards and distant buttes above the rim; the gate axis stays open toward Seal Spire."""
    skyline = model(court, "OuterSkyline")
    half, length = zone.court_width / 2, zone.court_length
    for i, (side, frac, y, size, yaw) in enumerate(
        (
            (-1, 0.12, 72, 1.6, 20),
            (1, 0.30, 92, 2.1, 140),
            (-1, 0.52, 104, 1.3, 260),
            (1, 0.70, 66, 1.2, 75),
            (-1, 0.86, 84, 1.9, 300),
            (1, 1.10, 110, 2.4, 200),
            (-1, 1.18, 70, 1.5, 45),
        )
    ):
        x = side * (half + 34 + 12 * (i % 3))
        blender_asset(skyline, "MeridianShardRock", (x, y, start + length * frac), yaw, (size, size, size),
                      cast_shadow=False)
    for i, (side, frac, height) in enumerate(((-1, 0.30, 84), (1, 0.62, 92), (-1, 0.94, 78))):
        blender_asset(skyline, "MeridianButteRidge", (side * (half + 58), 0, start + length * frac), 45 * i,
                      (1.6, height / 54.8, 1.5), cast_shadow=False)
    # A cloud sea below the plateau's far rim.
    for i, (side, frac, y, size) in enumerate(((-1, 0.2, 22, 1.6), (1, 0.45, 18, 1.9), (-1, 0.8, 26, 1.5), (1, 0.95, 24, 1.7))):
        blender_asset(skyline, "SealCloudRaft", (side * (half + 118), y, start + length * frac), 30 * i,
                      (size, size * 0.7, size), cast_shadow=False)


def forward_gate(court, zone, kit, z, next_width):
    gate = model(court, "ForwardGate")
    blender_asset(gate, GATE.mesh, (0, 0, z))
    edge = (max(next_width, zone.court_width) + 8) / 2
    half = GATE.opening / 2
    soffit = GATE.height - 8
    for side in (-1, 1):
        wing_start = half + 9.6
        span = (edge - wing_start) / 3
        for i, height in enumerate((kit.gate_height * 0.97, kit.gate_height * 1.19, kit.gate_height * 1.48)):
            x = side * (wing_start + (i + 0.5) * span)
            bend = z - (0, 2.6, 6.1)[i]
            depth = (6.4, 10.8, 16.4)[i]
            hidden_part(gate, f"Wing{side}_{i}", (x, height / 2, bend), (span + 0.07, height, depth), True)
            blender_asset(gate, "MeridianMesaRidge", (x, 0, bend + 1.2), 0,
                          ((span + 0.6) / 32.6, height / 31.6, depth / 15.0))
        hidden_part(gate, f"PierHull{side}", (side * (half + 4.5), soffit / 2, z), (9, soffit, 8.3), True)
        blender_asset(gate, "MeridianAmethystCluster", (side * (half + 15.5), kit.gate_height * 0.97, z - 1.2),
                      30 * side, (1.1, 1.1, 1.1))
    hidden_part(gate, "LintelHull", (0, soffit + 4, z), (GATE.opening + 18, 8, 7.25), True)
    sign(gate, "Destination", (0, GATE.height - 4.25, z - 4.36), (19.2, 3.3), kit.destination.upper(), "2C2A3E", "F1ECFF")
    return gate


def court_extra(court, zone, kit, start):
    length = zone.court_length
    cz = start + 0.55 * length
    ring = model(court, "ObservatoryRing")
    # Eight crystal pylons on the diagonals and four armillaries on pedestals between them.
    for k in range(8):
        theta = 22.5 + 45 * k
        x, z = polar(cz, 78.0, theta)
        pylon = model(ring, f"Pylon{k + 1}")
        blender_asset(pylon, "MeridianCourtPylon", (x, 0, z), theta + 180, (1.0, 1.0, 1.0))
        _hull(pylon, "PylonCollision", (x, 12, z), (PYLON_FOOT, 24, PYLON_FOOT), theta)
    for k in range(4):
        theta = 45 + 90 * k
        x, z = polar(cz, 80.0, theta)
        stand = model(ring, f"Armillary{k + 1}")
        _brick(stand, "Pedestal", (x, 0.7, z), (8.0, 1.4, 8.0), MESA_MID, yaw=theta)
        stud(part(stand, "PedestalCap", (x, 1.6, z), (8.6, 0.4, 8.6), CAP, yaw=theta))
        blender_asset(stand, "MeridianArmillary", (x, 1.8, z), theta + 180, (1.28, 1.28, 1.28))
    approach = model(court, "ProcessionalArmillaries")
    for k, dz in enumerate((16, 36)):
        for side in (-1, 1):
            x = side * 17.5
            stand = model(approach, f"Armillary{k + 1}_{side}")
            _brick(stand, "Pedestal", (x, 0.6, start + dz), (6.0, 1.2, 6.0), MESA_MID)
            stud(part(stand, "PedestalCap", (x, 1.35, start + dz), (6.5, 0.3, 6.5), CAP))
            blender_asset(stand, "MeridianArmillary", (x, 1.5, start + dz), side * 90, (1.0, 1.0, 1.0))
    corners = model(court, "CornerCrystals")
    half = zone.court_width / 2
    for k, (side, dz, asset, size) in enumerate(
        (
            (-1, 14, "MeridianAmethystSpire", 1.25),
            (1, 18, "MeridianAmethystSpire", 1.05),
            (-1, length - 16, "MeridianAmethystSpire", 1.1),
            (1, length - 14, "MeridianAmethystSpire", 1.3),
        )
    ):
        x = side * (half - 12)
        blender_asset(corners, asset, (x, 0, start + dz), 50 * k, (size, size, size))
        _hull(corners, "CrystalCollision", (x, 5 * size, start + dz), (3.6 * size, 10 * size, 3.6 * size))
        for j, (ox, oz) in enumerate(((5.5, -3.0), (-3.5, 5.5))):
            blender_asset(corners, "MeridianAmethystCluster", (x - side * abs(ox), 0, start + dz + oz), 60 * j + 15 * k,
                          (0.9, 0.9, 0.9))
