"""Seal Spire (zone 10) generator hooks. See world_zones/__init__.py for the names a zone module may define.

An authored design (no footage), per reference-analysis/build/production/world-one-zones-5-10-design.md:
the empyreal sanctum at World 1's summit. A smoke-marble terrace floats on a cloud
sea; its long edges are cloud banks over invisible collision hulls instead of
cliffs. Spires wearing golden seal rings stand in pairs along the margins with
pale gold banners hung between them, marble terraces and small temples float in
the far silhouette, and the Seal Spire behind the court is the tallest structure
in World 1. The fighting floor stays mid-tone with gold inlay at the margins only;
white and gold surfaces stay above eye level or outside the floor.

The court is a sanctum rotunda: a ring of marble columns with an entablature,
gold braziers and a seal-ring inlay at the platform margin. Its forward gate is
the Ascension Gate, the World 1 exit. The court generator keeps the gate's
Reserved attribute and ReservedSeal barrier (build_review_world, reserved=True).
The gate carries two physical states: model AscensionSeal (the golden seal that
closes it) and model AscensionOpen (a radiant departure plane behind the arch,
authored fully transparent and non-colliding; each part's OpenTransparency
attribute is its shown value). src/client/controllers/AscensionGateController.luau
swaps them for a local player whose WorldComplete attribute is true. World 2
travel stays reserved.

Painted meshes come from tools/blender_seal_assets.py (family SealPaint).
"""

import math

from blender_block_gates import Gate
from build_review_world import attributes, model, part, plate, prop
from world_art import blender_asset, sign, stud
from world_courts import CourtKit, floor_slab, hidden_part
from world_fields import _brick, _clear, _hull, _mark
from world_zones.meridian import circle_paving, flush_ring, glow, polar, radial_bar, set_props

# Brief palette: smoke-marble floor 6A6470, marble E9E4EC, gold D8B65C, seal glow F6E7A8, sky haze CFE3F5.
SMOKE, SMOKE_DARK, SMOKE_MID = "6A6470", "524C59", "857E8B"
MARBLE, MARBLE_SHADE, VEIN = "E9E4EC", "D6D0DC", "8C8594"
GOLD, GOLD_DARK, SEAL_GLOW, HAZE = "D8B65C", "A8873A", "F6E7A8", "CFE3F5"

FIELD_COLORS = (SMOKE, SMOKE_DARK, MARBLE, "F3F0F6", GOLD)
FIELD_GLOW = SEAL_GLOW
COURT_KIT = CourtKit(
    SMOKE,
    "concrete",
    ("777181", "7D7787", "736D7D", "7A7484"),
    MARBLE,
    SMOKE_DARK,
    "F3F0F6",
    GOLD,
    SEAL_GLOW,
    MARBLE_SHADE,
    "Ascension Gate",
    46,
)
# The Ascension Gate keeps the shared 28.8-stud opening; its soffit (height - 8)
# sizes the PierHulls and the generator's ReservedSeal.
GATE = Gate("SealAscensionGate", 28.8, 66, MARBLE, SMOKE_DARK, MARBLE_SHADE, GOLD, SEAL_GLOW)

SPIRE_BANNER_Y = 25.6   # SealSealSpire: banner rail between the 2nd and 3rd seal rings
LANDMARK_SCALE = 1.6    # SealSpireLandmark is 173 studs tall unscaled; placed it tops out near 262


def _spire(parent, zone, x, z, scale, yaw=0, check=True):
    if check:
        _clear(zone, x, z, 3.4 * scale)
    blender_asset(parent, "SealSealSpire", (x, 0, z), yaw, (scale, scale, scale))
    _hull(parent, "SpireCollision", (x, 20 * scale, z), (4.6 * scale, 40 * scale, 4.6 * scale), yaw)


def _brazier(parent, x, z, scale=1.0, base=0.0):
    group = model(parent, "Brazier")
    blender_asset(group, "SealBrazier", (x, base, z), 22.5, (scale, scale, scale))
    _hull(group, "BrazierCollision", (x, base + 3.5 * scale, z), (3.8 * scale, 7 * scale, 3.8 * scale))
    glow(group, "SealFlame", (x, base + 7.15 * scale, z), (2.9 * scale, 0.5 * scale, 2.9 * scale), SEAL_GLOW, yaw=45)
    glow(group, "SealFlameCore", (x, base + 7.75 * scale, z), (1.5 * scale, 0.9 * scale, 1.5 * scale), "FFF8E2")
    return group


def _banner_pair(parent, zone, x, z, gap, scale, axis="z"):
    """Two seal spires with a gold rail and a hanging banner between them."""
    for k in (-1, 1):
        if axis == "z":
            _spire(parent, zone, x, z + k * gap / 2, scale)
        else:
            _spire(parent, zone, x + k * gap / 2, z, scale)
    y = SPIRE_BANNER_Y * scale
    size = (0.5, 0.5, gap) if axis == "z" else (gap, 0.5, 0.5)
    part(parent, "BannerRail", (x, y + 0.2, z), size, GOLD, "metal", collide=False)
    # The banner's painted face turns toward the floor.
    yaw = (90 if x > 0 else -90) if axis == "z" else 0
    blender_asset(parent, "SealBanner", (x, y, z), yaw, (scale, scale, scale), cast_shadow=False)


# ── Field ───────────────────────────────────────────────────────────────────


def floor(field, zone):
    """Smoke-marble flagstones: a studded collision floor, faint joints and gently varied stones."""
    centre = zone.start + zone.length / 2
    stud(plate(field, "Floor", 0, centre, zone.width, zone.length, SMOKE, "plastic"))
    marble = model(field, "SmokeMarble")
    pitch = 24.0
    cols = int(zone.width // pitch)
    rows = int(zone.length // pitch)
    x0 = -cols * pitch / 2
    for r in range(rows):
        for c in range(cols):
            key = (r * 7 + c * 3 + (r * c) % 5) % 6
            if key not in (1, 4):
                continue
            tone = ("6E6874", "66606C")[key == 4]
            x, z = x0 + (c + 0.5) * pitch, zone.start + (r + 0.5) * pitch + (zone.length - rows * pitch) / 2
            tile = part(marble, f"Stone{r + 1}_{c + 1}", (x, -0.05, z), (pitch - 0.3, 0.2, pitch - 0.3), tone,
                        collide=False)
            stud(set_props(tile, CastShadow=False))
    for c in range(cols + 1):
        x = x0 + c * pitch
        if abs(x) < zone.width / 2 - 1:
            _mark(marble, f"JointX{c}", x, centre, 0.3, zone.length, "625C69", y=0.09)
    for r in range(rows + 1):
        z = zone.start + r * pitch + (zone.length - rows * pitch) / 2
        _mark(marble, f"JointZ{r}", 0, z, zone.width, 0.3, "625C69", y=0.09)
    # Pale gold inlay runs only along the margins, far from the pockets and the centre lane.
    inlay = model(field, "GoldInlay")
    edge = zone.width / 2
    for side in (-1, 1):
        x = side * (edge - 14)
        _clear(zone, x, centre - zone.length / 4, 2)
        _mark(inlay, f"Strip{side}", x, centre, 1.0, zone.length - 4, GOLD, y=0.135)
        _mark(inlay, f"Fillet{side}", x - side * 1.6, centre, 0.3, zone.length - 4, GOLD_DARK, y=0.135)
        for k in range(int(zone.length // 48)):
            z = zone.start + 24 + k * 48
            _mark(inlay, f"Lozenge{side}_{k + 1}", x, z, 2.2, 2.2, GOLD, yaw=45, y=0.18)
            _mark(inlay, f"Rung{side}_{k + 1}", side * (edge - 7.5), z, 11.5, 0.6, GOLD_DARK, y=0.135)


def perimeter(field, zone, rng):
    """Invisible hulls under marble curbs; cloud banks, floating terraces and a cloud sea beyond."""
    edge, start, length = zone.width / 2, zone.start, zone.length
    rim = model(field, "CloudEdge")
    for side in (-1, 1):
        _hull(rim, f"Boundary{side}", (side * (edge + 1), 43, start + length / 2), (2.0, 88, length))
        curb = _brick(rim, f"Curb{side}", (side * (edge - 1.5), 0.6, start + length / 2), (3.0, 1.2, length), VEIN)
        stud(curb, ("Top", "Left", "Right"))
        part(rim, f"CurbGilt{side}", (side * (edge - 3.05), 1.0, start + length / 2), (0.25, 0.5, length), GOLD,
             "metal", collide=False)
        banks = model(rim, f"{'East' if side > 0 else 'West'}Banks")
        count = math.ceil(length / 29)
        for i in range(count):
            z = start + (i + 0.5) * length / count + rng.uniform(-3, 3)
            # Front row spills over the curb; the back row towers behind it.
            blender_asset(banks, "SealCloudBank", (side * (edge + 7), -1.0, z), side * 90,
                          (rng.uniform(0.78, 0.95), rng.uniform(0.55, 0.8), 0.8), cast_shadow=False)
            blender_asset(banks, "SealCloudBank", (side * (edge + 25), -2.0, z + 14), side * 90 + 180 * (i % 2),
                          (rng.uniform(1.0, 1.2), rng.uniform(1.25, 1.85), 1.0), cast_shadow=False)
            if i % 2 == 0:
                blender_asset(banks, "SealCloudBank", (side * (edge + 50), -6.0, z + 6), side * 90,
                              (1.5, rng.uniform(1.9, 2.6), 1.3), cast_shadow=False)
    # Floating marble terraces with seal spires, then temples further out.
    terraces = model(field, "FloatingTerraces")
    for side in (-1, 1):
        for j in range(6):
            x = side * rng.uniform(edge + 62, edge + 84)
            z = start + (j + 0.5) * length / 6 + rng.uniform(-16, 16)
            y = rng.uniform(8, 26)
            size = rng.uniform(1.0, 1.45)
            group = model(terraces, f"Terrace{'E' if side > 0 else 'W'}{j + 1}")
            blender_asset(group, "SealTerraceRidge", (x, y, z), rng.randrange(4) * 90, (size, size, size),
                          cast_shadow=False)
            spire = rng.uniform(1.0, 1.35)
            blender_asset(group, "SealSealSpire", (x, y, z), 0, (spire, spire, spire), cast_shadow=False)
            if j % 2:
                blender_asset(group, "SealSealSpire", (x + side * 6 * size, y, z + 7 * size), 0,
                              (spire * 0.7,) * 3, cast_shadow=False)
    temples = model(field, "FloatingTemples")
    for side in (-1, 1):
        for j in range(4):
            x = side * rng.uniform(205, 290)
            z = start + (j + 0.5) * length / 4 + rng.uniform(-30, 30)
            size = rng.uniform(1.4, 2.2)
            blender_asset(temples, "SealFloatingTemple", (x, rng.uniform(34, 92), z), rng.randrange(360),
                          (size, size, size), cast_shadow=False)
    sea = model(field, "CloudSea")
    haze = part(sea, "SkyHaze", (0, -34, start + length / 2 + 120), (1400, 1, 1200), HAZE, collide=False)
    set_props(haze, CastShadow=False)
    for side in (-1, 1):
        for j in range(9):
            x = side * rng.uniform(150, 420)
            z = start - 60 + j * (length + 400) / 8 + rng.uniform(-30, 30)
            size = rng.uniform(2.2, 4.0)
            blender_asset(sea, "SealCloudRaft", (x, rng.uniform(-22, -9), z), rng.randrange(360),
                          (size, size * 0.6, size), cast_shadow=False)


def field_kit(field, zone, rng):
    edge, start, length = zone.width / 2, zone.start, zone.length
    sanctum = model(field, "SealSanctum")
    # The entry pair answers Meridian's observatory gate.
    entry = model(sanctum, "EntrySpires")
    for side in (-1, 1):
        _spire(entry, zone, side * 28, start + 18, 1.12)
        _brazier(entry, side * 22, start + 12, 0.9)
    margins = model(sanctum, "MarginSpires")
    for side in (-1, 1):
        for k, dz in enumerate((70, 170, 280, 385)):
            pair = model(margins, f"Pair{'E' if side > 0 else 'W'}{k + 1}")
            _banner_pair(pair, zone, side * (edge - 9), start + dz + side * 12, 16, 1.0 + 0.08 * ((k + side) % 3))
    # The Seal Spire stands behind the court; persistent so the route can see it from afar.
    landmark = model(field, "SealSpireLandmark")
    prop(landmark.find("Properties"), "token", "ModelStreamingMode", 2)
    gate_z = start + length + zone.court_length
    z = gate_z + 84
    blender_asset(landmark, "SealTerraceRidge", (0, -15.4, z), 0, (2.7, 1.8, 2.9), cast_shadow=False)
    blender_asset(landmark, "SealSpireLandmark", (0, -15.4, z), 0, (LANDMARK_SCALE,) * 3)
    for k, (dx, dz, size) in enumerate(((-26, -18, 2.4), (24, 10, 2.8), (-8, 30, 2.2), (30, -26, 2.0))):
        blender_asset(landmark, "SealCloudRaft", (dx, -20 + k, z + dz), 40 * k, (size, size * 0.55, size),
                      cast_shadow=False)


def islands(field, zone, rng):
    """A marble shrine across from each pocket on the far side of the floor."""
    group = model(field, "Shrines")
    for i, (px, dz) in enumerate(zone.pockets, 1):
        side = -1 if px > 0 else 1
        x, z = side * 74, zone.start + dz + (i - 2) * 6
        _clear(zone, x, z, 11)
        shrine = model(group, f"Shrine{i}")
        dais = _brick(shrine, "Dais", (x, 0.6, z), (13.0, 1.2, 13.0), VEIN)
        stud(dais, ("Top",))
        part(shrine, "DaisGilt", (x, 1.25, z), (13.4, 0.1, 13.4), GOLD, "metal", collide=False)
        stud(part(shrine, "DaisTop", (x, 1.35, z), (12.2, 0.2, 12.2), SMOKE_MID, collide=False))
        if i == 2:
            blender_asset(shrine, "SealFloatingTemple", (x, 2.3, z), 22.5, (0.85, 0.85, 0.85))
            _hull(shrine, "TempleCollision", (x, 8, z), (12, 13, 12))
        else:
            _spire(shrine, zone, x, z, 0.78 if i == 1 else 0.9, check=False)
            for k in (-1, 1):
                _brazier(shrine, x + k * 4.4, z + (-k if i == 1 else k) * 4.4, 0.62, base=1.45)


def entrance(field, zone):
    """Field-to-court approach: marble pylons frame the doorway; cloud banks bank up against the screen wall."""
    wings = model(field, "CourtApproach")
    finish = zone.start + zone.length
    span = (zone.width + 12) / 2 - 11
    for side in (-1, 1):
        x = side * (11 + span / 2)
        # Thin cloud returns stay on the field side of the screen wall and clear of the jamb pylons.
        first = 19.0
        return_width = zone.width / 2 + 9 - first
        returns = math.ceil(return_width / 35)
        width = return_width / returns
        for i in range(returns):
            progress = i / max(1, returns - 1)
            height = 24 + 30 * progress + (3 if side == 1 else 0)
            x_return = side * (first + (i + 0.5) * width)
            blender_asset(wings, "SealCloudBank", (x_return, -2.0, finish - 6.5), 0,
                          ((width + 6) / 42.8, height / 21, 0.45), cast_shadow=False)
        _brick(wings, f"ScreenWall{side}", (x, 5, finish - 0.8), (span, 10, 3.4), VEIN)
        _brick(wings, f"WallCoping{side}", (x + side * 0.25, 10.25, finish - 0.8), (span - 0.5, 0.9, 3.9), GOLD,
               collide=False)
        # Jamb pylons: smoke-marble footing below eye level, white marble and gold above it.
        jx, jz = side * 13.3, finish - 1.4
        _brick(wings, f"Jamb{side}", (jx, 6, jz), (4.6, 12, 5.6), SMOKE_MID)
        part(wings, f"JambGilt{side}", (jx, 12.2, jz), (4.9, 0.4, 5.9), GOLD, "metal", collide=False)
        _brick(wings, f"JambUpper{side}", (jx, 17.2, jz), (4.2, 9.6, 5.2), MARBLE, collide=False)
        stud(part(wings, f"Shoulder{side}", (side * 14.6, 22.4, jz), (7, 0.8, 6), GOLD, collide=False))
        stud(part(wings, f"ShoulderSlab{side}", (side * 14.6, 23.2, jz), (7.4, 0.8, 6.4), MARBLE, collide=False))
        _brick(wings, f"Pylon{side}", (side * 17.6, 12, jz - 0.4), (4.0, 24, 4.8), MARBLE_SHADE, collide=False)
        part(wings, f"PylonGilt{side}", (side * 17.6, 24.3, jz - 0.4), (4.4, 0.6, 5.2), GOLD, "metal", collide=False)
        for j in range(1, 4):
            px = 11 + j * span / 4
            part(wings, f"Pilaster{side}_{j}", (side * px, 5.5, finish - 2.55), (1.6, 11, 0.4), MARBLE_SHADE,
                 collide=False)
        _spire(wings, zone, side * 24, finish - 9, 0.95, check=False)


# ── Court ───────────────────────────────────────────────────────────────────

COLONNADE_RADIUS = 76.0


def pave_court(court, zone, kit, start):
    width, length = zone.court_width, zone.court_length
    stud(plate(court, "Floor", 0, start + length / 2, width, length, kit.ground, kit.ground_material))
    cz = start + 0.55 * length
    rotunda = model(court, "RotundaFloor")
    circle_paving(rotunda, cz, 61.0, kit.slabs, kit.shadow)
    for tile in flush_ring(rotunda, "MarginBand", 0, cz, 60.0, 12.4, "7E7887", 44, top=0.14):
        stud(tile)
    # The seal-ring inlay: two gold rings, sun-ray ticks and four seal glyphs, all at the margin.
    flush_ring(rotunda, "SealRingInner", 0, cz, 56.0, 0.9, GOLD, 40, top=0.18, material="metal")
    flush_ring(rotunda, "SealRingOuter", 0, cz, 66.6, 1.2, GOLD, 48, top=0.18, material="metal")
    for tile in flush_ring(rotunda, "OuterBand", 0, cz, 69.1, 3.8, VEIN, 48, top=0.14):
        stud(tile)
    for k in range(24):
        theta = 15 * k
        if theta % 90 == 45:
            x, z = polar(cz, 61.3, theta)
            _mark(rotunda, f"SealGlyph{k}", x, z, 3.4, 3.4, GOLD, yaw=theta + 45, y=0.19)
            glow(rotunda, f"SealGlyphCore{k}", (x, 0.225, z), (1.3, 0.06, 1.3), SEAL_GLOW, yaw=theta + 45)
        else:
            radial_bar(rotunda, f"SunRay{k + 1}", 0, cz, theta, 57.2, 65.4 if k % 2 == 0 else 62.4,
                       0.5, GOLD_DARK, top=0.18, material="metal")
    approach = model(court, "Processional")
    end = cz - 71.0
    rows = 4
    pitch = (end - start) / rows
    for row in range(rows):
        z = start + (row + 0.5) * pitch
        for col, x in enumerate((-5.6, 5.6)):
            stud(floor_slab(approach, f"Flag{row + 1}_{col + 1}", x, z, 11.08, pitch - 0.12, kit.slabs[(row + col) % 4]))
        for side in (-1, 1):
            floor_slab(approach, f"Edge{row + 1}_{side}", side * 11.7, z, 1.0, pitch - 0.1, GOLD_DARK, 0.12)
    floor_slab(approach, "JointBed", 0, (start + end) / 2, 22.6, end - start, kit.shadow, 0.055)


def court_rim(court, zone, kit, start):
    """A marble parapet over invisible hulls, with cloud banks and floating spires beyond."""
    width, length = zone.court_width, zone.court_length
    half = width / 2
    rim = model(court, "SanctumRim")
    bays = max(3, math.ceil(length / 32))
    pitch = length / bays
    for side in (-1, 1):
        hidden_part(rim, f"RimHull{side}", (side * (half + 1.5), 32, start + length / 2), (3, 64, length), True)
        for j in range(bays):
            z = start + (j + 0.5) * pitch
            parapet = part(rim, f"Parapet{side}_{j}", (side * (half + 1.6), 2.2, z), (3.2, 4.4, pitch + 0.05), VEIN,
                           collide=False)
            stud(parapet, ("Left" if side > 0 else "Right", "Top"))
            stud(part(rim, f"ParapetCap{side}_{j}", (side * (half + 1.6), 4.75, z), (3.8, 0.7, pitch + 0.3), MARBLE,
                      collide=False))
            part(rim, f"ParapetGilt{side}_{j}", (side * (half + 1.6), 4.3, z), (3.9, 0.2, pitch + 0.32), GOLD, "metal",
                 collide=False)
            stud(part(rim, f"Post{side}_{j}", (side * (half + 1.6), 3.0, z - pitch / 2), (4.2, 6.0, 4.2), MARBLE_SHADE,
                      collide=False), ("Top", "Front", "Back", "Left", "Right"))
            blender_asset(rim, "SealCloudBank", (side * (half + 12), -1.5, z), side * 90 + 180 * (j % 2),
                          (0.85, 0.7 + 0.12 * ((j + side) % 3), 0.85), cast_shadow=False)
            blender_asset(rim, "SealCloudBank", (side * (half + 30), -3.0, z + 9), side * 90,
                          (1.15, 1.2 + 0.15 * (j % 3), 1.05), cast_shadow=False)


def cliff_silhouettes(court, zone, kit, start):
    """Floating terraces and temples around the rotunda; the gate axis stays clear for the landmark."""
    skyline = model(court, "OuterSkyline")
    half, length = zone.court_width / 2, zone.court_length
    for i, (side, frac, y, size) in enumerate(((-1, 0.18, 18, 1.4), (1, 0.42, 26, 1.2), (-1, 0.70, 12, 1.5), (1, 0.92, 20, 1.3))):
        x = side * (half + 66 + 8 * (i % 2))
        group = model(skyline, f"Terrace{i + 1}")
        blender_asset(group, "SealTerraceRidge", (x, y, start + length * frac), 90 * i, (size,) * 3, cast_shadow=False)
        blender_asset(group, "SealSealSpire", (x, y, start + length * frac), 0, (1.3,) * 3, cast_shadow=False)
        blender_asset(group, "SealSealSpire", (x + side * 7, y, start + length * frac - 6), 0, (0.9,) * 3, cast_shadow=False)
    for i, (side, frac, y, size, yaw) in enumerate(((-1, 0.3, 58, 2.0, 10), (1, 0.75, 72, 2.4, 70), (-1, 1.15, 88, 1.8, 30), (1, 1.25, 50, 1.6, 200))):
        blender_asset(skyline, "SealFloatingTemple", (side * (half + 120 + 20 * i), y, start + length * frac), yaw,
                      (size,) * 3, cast_shadow=False)
    for i, (side, frac, size) in enumerate(((-1, 0.1, 3.0), (1, 0.35, 3.4), (-1, 0.6, 2.8), (1, 0.9, 3.2), (-1, 1.2, 3.0), (1, 1.3, 2.6))):
        blender_asset(skyline, "SealCloudRaft", (side * (half + 75), -14, start + length * frac), 50 * i,
                      (size, size * 0.6, size), cast_shadow=False)


def _open_layer(parent, name, pos, size, color, shown, shape="block"):
    """An AscensionOpen part: authored hidden and non-colliding; OpenTransparency is its shown value."""
    # A cylinder's axis is local X; a quarter turn about Y faces the disc down the route.
    item = part(parent, name, pos, size, color, "neon", collide=False, shape=shape,
                yaw=90 if shape == "cylinder" else 0)
    set_props(item, Transparency=1, CastShadow=False)
    attributes(item, {"OpenTransparency": shown})
    return item


def forward_gate(court, zone, kit, z, next_width):
    """The Ascension Gate: golden arch, sealed and opened states, reserved barrier kept by the generator."""
    gate = model(court, "ForwardGate")
    blender_asset(gate, GATE.mesh, (0, 0, z))
    edge = (max(next_width, zone.court_width) + 8) / 2
    half = GATE.opening / 2
    soffit = GATE.height - 8
    for side in (-1, 1):
        wing_start = half + 10.6
        span = (edge - wing_start) / 3
        for i, height in enumerate((kit.gate_height * 0.97, kit.gate_height * 1.19, kit.gate_height * 1.48)):
            x = side * (wing_start + (i + 0.5) * span)
            bend = z - (0, 2.6, 6.1)[i]
            depth = (6.4, 10.8, 16.4)[i]
            hidden_part(gate, f"Wing{side}_{i}", (x, height / 2, bend), (span + 0.07, height, depth), True)
            # Three set-back tiers: smoke-marble footing, shaded marble, white marble crown.
            low = part(gate, f"WingFooting{side}_{i}", (x, 6.0, bend), (span + 0.07, 12.0, depth), VEIN, collide=False)
            stud(low, ("Front", "Back", "Left", "Right", "Top"))
            part(gate, f"WingGilt{side}_{i}", (x, 12.15, bend), (span + 0.12, 0.3, depth + 0.1), GOLD, "metal",
                 collide=False)
            mid_top = 12.3 + (height - 12.3) * 0.58
            mid = part(gate, f"WingTier{side}_{i}", (x, (12.3 + mid_top) / 2, bend + 0.6), (span - 2.4, mid_top - 12.3,
                       depth - 1.2), MARBLE_SHADE, collide=False)
            stud(mid, ("Front", "Back", "Left", "Right", "Top"))
            part(gate, f"WingCornice{side}_{i}", (x, mid_top + 0.35, bend + 0.6), (span - 1.8, 0.7, depth - 0.6), GOLD,
                 "metal", collide=False)
            crown = part(gate, f"WingCrown{side}_{i}", (x, (mid_top + 0.7 + height) / 2, bend + 1.2),
                         (span - 5.2, height - mid_top - 0.7, depth - 2.4), MARBLE, collide=False)
            stud(crown, ("Front", "Back", "Left", "Right"))
            stud(part(gate, f"WingCoping{side}_{i}", (x, height + 0.5, bend + 1.2), (span - 4.6, 1.0, depth - 1.8), GOLD,
                      collide=False))
            for k in (-1, 1):
                part(gate, f"WingPanel{side}_{i}_{k}", (x + k * span * 0.2, (mid_top + 0.7 + height) / 2,
                     bend + 1.2 - (depth - 2.4) / 2 - 0.12), (span * 0.16, (height - mid_top) * 0.62, 0.3), VEIN,
                     collide=False)
            if i:
                blender_asset(gate, "SealSealSpire", (x, height + 1.0, bend + 1.2), 0, (0.6, 0.6, 0.6), cast_shadow=False)
        hidden_part(gate, f"PierHull{side}", (side * (half + 4.5), soffit / 2, z), (9, soffit, 8.3), True)
    hidden_part(gate, "LintelHull", (0, soffit + 4, z), (GATE.opening + 18, 8, 7.25), True)
    sign(gate, "Destination", (0, GATE.height - 4.25, z - 4.86), (19.2, 3.3), kit.destination.upper(), "3A3341", "F8EFCF")
    # Sealed state: the golden seal fills the arch in front of the reserved barrier.
    sealed = model(gate, "AscensionSeal")
    blender_asset(sealed, "SealAscensionSeal", (0, 0, z - 1.6))
    # Opened state: a radiant departure plane behind the arch, hidden until World 1 is complete.
    opened = model(gate, "AscensionOpen")
    _open_layer(opened, "DepartureHalo", (0, 41.0, z + 5.2), (0.3, 30.0, 30.0), SEAL_GLOW, 0.35, shape="cylinder")
    _open_layer(opened, "DeparturePlane", (0, 28.5, z + 5.8), (31.0, 57.0, 0.4), "FFF4D8", 0.4)
    _open_layer(opened, "DepartureVeil", (0, 33.0, z + 7.6), (44.0, 66.0, 0.4), HAZE, 0.3)
    _open_layer(opened, "AscensionBeam", (0, 160.0, z + 10.0), (20.0, 320.0, 20.0), "FFF6DA", 0.7)
    _open_layer(opened, "DepartureThreshold", (0, 0.14, z + 1.4), (28.4, 0.08, 2.4), SEAL_GLOW, 0.2)
    return gate


def court_extra(court, zone, kit, start):
    length = zone.court_length
    cz = start + 0.55 * length
    colonnade = model(court, "Rotunda")
    angles = [15 + 30 * k for k in range(12)]
    for k, theta in enumerate(angles):
        x, z = polar(cz, COLONNADE_RADIUS, theta)
        column = model(colonnade, f"Column{k + 1}")
        blender_asset(column, "SealSanctumColumn", (x, 0, z), theta, (1.05, 1.05, 1.05))
        _hull(column, "ColumnCollision", (x, 11, z), (3.0, 22, 3.0), theta)
    top = 21.1 * 1.05
    chord = 2 * COLONNADE_RADIUS * math.sin(math.radians(15))
    for k, theta in enumerate(angles):
        mid = theta + 15
        if mid % 180 == 0:
            continue  # the entrance and the Ascension Gate stay open
        x, z = polar(cz, COLONNADE_RADIUS * math.cos(math.radians(15)), mid)
        beam = part(colonnade, f"Architrave{k + 1}", (x, top + 0.8, z), (chord + 3.6, 1.6, 3.4), MARBLE, yaw=mid,
                    collide=False)
        stud(beam)
        part(colonnade, f"Frieze{k + 1}", (x, top + 1.85, z), (chord + 3.7, 0.5, 3.6), GOLD, "metal", yaw=mid, collide=False)
        stud(part(colonnade, f"Cornice{k + 1}", (x, top + 2.4, z), (chord + 4.2, 0.6, 4.2), "F3F0F6", yaw=mid,
                  collide=False))
    braziers = model(court, "Braziers")
    for theta in (30, 90, 150, 210, 270, 330):
        x, z = polar(cz, 71.5, theta)
        _brazier(braziers, x, z, 1.0)
    for side in (-1, 1):
        _brazier(braziers, side * 17.5, start + 20, 0.9)
        _brazier(braziers, side * 17.5, start + 40, 0.9)
    # The reserved barrier reads as a pale veil; its collision is unchanged.
    for item in court.iter("Item"):
        if item.findtext("Properties/string") == "ReservedSeal":
            set_props(item, Transparency=0.62)
