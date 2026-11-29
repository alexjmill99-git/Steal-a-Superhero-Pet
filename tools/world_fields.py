"""The ten expedition landscapes of the walkable World 1 place. Coordinates are studs.

Zones 1–4 are dressed with painted Blender meshes. Zones 5–10 are parts-only
greybox-plus kits; 8–10 are labeled fixtures awaiting footage.
"""

import math
import random
from itertools import pairwise

import world_zones
from build_review_world import BRASS, disc, model, part, plate, prop
from world_art import beam, blender_asset, ellipsoid, sign, stud

# Base, shaded wall, sun-facing rock, shelf cap and accent. These are original
# colors. The sequence of ground/vegetation changes follows recording A's route.
COLORS = {
    "CalibrationYard": ("A0EC48", "748489", "ADBAB3", "B2DB66", "EAC264"),
    "RelayGrove": ("6CD748", "556E67", "859188", "69BA4D", "6DDFB5"),
    "SunwellBasin": ("F0CA90", "A86445", "D29462", "EDB77D", "FFCC58"),
    "RimeArray": ("D5EAF8", "526B88", "8196AD", "EAF6F9", "80DFED"),
    # Zones 5–10 keep the fighting floor mid or dark so red ground warnings read.
    "CinderWorks": ("4B4748", "342D2C", "5E5350", "8C7D72", "C4622F"),
    "ReclaimYard": ("687062", "4C514D", "7E837D", "AAB0A8", "5E9E3C"),
    "ConductorTerrace": ("5A626F", "3F4655", "6F7888", "B6BECA", "D7B159"),
    "BulwarkSpan": ("756F67", "58534D", "8C857C", "BFB8AC", "D9A441"),
    "MeridianReach": ("696C7B", "4E4D5F", "817F96", "C4C1D7", "8C7AD6"),
    "SealSpire": ("5E5963", "49434F", "776F7E", "D0C7D7", "BCA766"),
}
# Emissive accents: vents, green filters, relay shields and fixture keys.
GLOW = {
    "CinderWorks": "FF8A3D",
    "ReclaimYard": "8BEA52",
    "ConductorTerrace": "74E8FF",
    "BulwarkSpan": "F5C04F",
    "MeridianReach": "B9A6FF",
    "SealSpire": "F6E7A8",
}
# Fixed props keep this far from a pocket center, and 10 studs from the centre lane.
POCKET_CLEARANCE = 18

BATTLEMENTS = {
    "CalibrationYard": "YardBattlement",
    "RelayGrove": "GroveBattlement",
    "SunwellBasin": "MesaBattlement",
    "RimeArray": "IceBattlement",
}


def _brick(parent, name, pos, size, color, **kwargs):
    tile = part(parent, name, pos, size, color, "plastic", **kwargs)
    stud(tile, ("Top", "Left", "Right", "Front", "Back"))
    return tile


def _hull(parent, name, pos, size, yaw=0):
    hull = part(parent, name, pos, size, "FFFFFF", yaw=yaw)
    prop(hull.find("Properties"), "float", "Transparency", 1)
    prop(hull.find("Properties"), "bool", "CastShadow", "false")
    return hull


def _mark(parent, name, x, z, width, depth, color, *, yaw=0, y=0.052):
    tile = part(parent, name, (x, y, z), (width, 0.065, depth), color, yaw=yaw, collide=False)
    prop(tile.find("Properties"), "bool", "CastShadow", "false")


def _oval(parent, name, x, z, width, depth, color, *, yaw=0, y=0.045):
    tile = part(
        parent,
        name,
        (x, y, z),
        (0.055, width, depth),
        color,
        shape="cylinder",
        roll=90,
        yaw=yaw,
        collide=False,
    )
    prop(tile.find("Properties"), "bool", "CastShadow", "false")


def _stone(parent, asset, x, z, width, height, depth, yaw):
    # Neutral origin and measured Blender bounds, in Roblox X/Y/Z order.
    blender_asset(parent, asset, (x, 0, z), yaw, (width / 8.41, height / 4.17, depth / 6.48))


def _escarpment(parent, zone, rng):
    cliffs = model(parent, "Escarpments")
    edge = zone.width / 2
    count = math.ceil(zone.length / 43)
    span = zone.length / count
    ridge = BATTLEMENTS[zone.name]
    for side in (-1, 1):
        # One continuous hull per edge. The overlapping rock meshes provide all
        # visible geology; players cannot walk through the joins or off the floor.
        _hull(
            cliffs,
            f"Boundary{side}",
            (side * (edge + 1), 43, zone.start + zone.length / 2),
            (2.0, 88, zone.length),
        )
        for i in range(count):
            z = zone.start + (i + 0.5) * span
            group = model(cliffs, f"{'East' if side > 0 else 'West'}Ridge{i + 1:02d}")
            near_h = rng.uniform(45, 68)
            far_h = rng.uniform(70, 98)
            yaw = side * 90
            recess = rng.uniform(-1.1, 1.8)
            # Upper courses sit back into the rear face of the lower course.
            # Breaking the climb across five physical ledges preserves the
            # source mesh's square stud scale even on the 98-stud skyline.
            courses = (
                (4.0, 0, near_h * 0.68, 0, 1.12, True),
                (10.6, near_h * 0.27, near_h * 0.73, 0.45, 1.23, True),
                (20.3, -0.12, far_h * 0.49, 1.0, 1.30, False),
                (24.6, far_h * 0.225, far_h * 0.50, 0.56, 1.24, False),
                (29.5, far_h * 0.47, far_h * 0.53, 0.34, 1.10, False),
            )
            length_scale = (span + 1.8) / 32
            for inset, base, height, offset, depth_scale, cast_shadow in courses:
                blender_asset(
                    group,
                    ridge,
                    (side * (edge + inset + recess), base, z + offset),
                    yaw,
                    (length_scale, height / 32, depth_scale),
                    cast_shadow=cast_shadow,
                )
            if zone.name == "RelayGrove" and i % 2 == (side + 1) // 2:
                # The highest Grove block is centered at Blender +10.1X,+1.55Y.
                _broadleaf(
                    group,
                    side * (edge + 29.5 + recess + 1.55 * 1.1),
                    z + 0.34 + side * 10.1 * length_scale,
                    11 + i % 4,
                    90 * i,
                    base=far_h - 0.34,
                    cast_shadow=False,
                )
            if zone.name == "CalibrationYard" and (i + (side + 1) // 2) % 3 == 1:
                _broadleaf(
                    group,
                    side * (edge + 29.5 + recess + 2.45 * 1.1),
                    z + 0.34 + side * 0.55 * length_scale,
                    9.5 + i % 3,
                    90 * i,
                    base=far_h - 0.32,
                    cast_shadow=False,
                )


def _entrance(field, zone):
    wings = model(field, "CourtApproach")
    finish = zone.start + zone.length
    _, shadow, face, cap, accent = COLORS[zone.name]
    # 22-stud opening, measured between the inner faces of the jambs.
    span = (zone.width + 12) / 2 - 11
    for side in (-1, 1):
        x = side * (11 + span / 2)
        # Fold the canyon across the end of the field. The recessed inner
        # shoulder leaves the straight 22-stud doorway readable at eye level.
        return_width = zone.width / 2 + 9 - 11.35
        returns = math.ceil(return_width / 35)
        width = return_width / returns
        for i in range(returns):
            progress = i / max(1, returns - 1)
            height = 22 + 30 * progress + (3 if side == 1 else 0)
            x_return = side * (11.35 + (i + 0.5) * width)
            if zone.name not in BATTLEMENTS:
                # Parts-only regions fold the same stepped return in plain courses.
                depth = 14 * (0.64 + progress * 0.27)
                at = (x_return, height / 2 - 0.03, finish - 1.2 + progress * 2.1)
                block = _brick(wings, f"Return{side}_{i + 1}", at, (width + 0.1, height, depth), (face, shadow)[i % 2], collide=False)
                stud(block, ("Top", "Front", "Back"))
                part(wings, f"ReturnCap{side}_{i + 1}", (at[0], height + 0.5, at[2]), (width + 0.3, 1, depth + 0.6), cap, collide=False)
                continue
            blender_asset(
                wings,
                BATTLEMENTS[zone.name],
                (x_return, -0.03, finish - 1.2 + progress * 2.1),
                0,
                ((width + 0.1) / 32.07, height / 32, 0.64 + progress * 0.27),
            )
        _brick(wings, f"ScreenWall{side}", (x, 5, finish - 0.8), (span, 10, 3.4), face)
        _brick(
            wings,
            f"WallCoping{side}",
            (x + side * 0.25, 10.15, finish - 0.8),
            (span - 0.5, 1.1, 3.9),
            cap,
            collide=False,
        )
        _brick(wings, f"Jamb{side}", (side * 13.3, 7, finish - 1.4), (4.6, 14, 5.6), shadow)
        part(wings, f"Shoulder{side}", (side * 14.6, 14, finish - 1.4), (7, 1.5, 6), cap)
        part(
            wings,
            f"RouteStud{side}",
            (side * 13.3, 11.7, finish - 4.29),
            (1.15, 1.15, 0.18),
            accent,
            roll=45,
            collide=False,
        )
        for j in range(1, 4):
            px = 11 + j * span / 4
            part(
                wings,
                f"Abutment{side}_{j}",
                (side * px, 5.5, finish - 1.5),
                (2.6, 11, 5),
                shadow,
                collide=False,
            )


def _tuft(parent, x, z, color, height, yaw):
    for i, lean in enumerate((-23, 8, 32)):
        part(
            parent,
            f"Blade{i + 1}",
            (x + (i - 1) * 0.5, height * 0.38, z + (i % 2) * 0.35),
            (0.55, height * (1 - 0.15 * (i % 2)), 0.33),
            color,
            yaw=yaw,
            roll=lean,
            collide=False,
        )


def _instrument(parent, x, z, height, broken=False):
    frame = model(parent, "FracturedMeasure" if broken else "SurveyStandard")
    _brick(frame, "Plinth", (x, 0.6, z), (5.5, 1.2, 4.7), "748587")
    part(frame, "Foot", (x, 1.55, z), (3.3, 1.1, 3.2), "CCD0BA")
    _brick(frame, "Limestone", (x, 1.9 + height / 2, z), (2.75, height, 2.7), "AEC0AE")
    if not broken:
        part(frame, "Capital", (x, height + 1.95, z), (4.1, 1.05, 4.1), "EBD493")
    for i in range(1, int(height / 2.4) + 1):
        part(
            frame,
            f"Gauge{i}",
            (x - 0.55, 1.8 + 2.15 * i, z - 1.39),
            (1.15 if i % 2 else 0.65, 0.2, 0.13),
            "607674",
            collide=False,
        )


def _wheel(parent, name, x, y, z, r, rim, center):
    wheel = model(parent, name)
    # Open wheel catches the sky between the spokes. Built in the XY plane.
    vertices = [
        (x + r * math.cos(i * math.tau / 12), y + r * math.sin(i * math.tau / 12), z) for i in range(12)
    ]
    for i, a in enumerate(vertices):
        b = vertices[(i + 1) % 12]
        beam(wheel, f"Rim{i + 1}", a, b, max(0.55, r * 0.13), 1.25, rim, "metal")
        if i % 3 == 0:
            beam(wheel, f"Spoke{i + 1}", a, (x, y, z), r * 0.12, 0.82, center)
    part(
        wheel,
        "Axle",
        (x, y, z),
        (3.3, r * 0.43, r * 0.43),
        BRASS,
        "metal",
        shape="cylinder",
        yaw=90,
        collide=False,
    )


def _yard(field, zone, rng):
    props = model(field, "SurveyRuins")
    for side in (-1, 1):
        for i, fraction in enumerate((0.08, 0.30, 0.53, 0.73, 0.89)):
            x = side * (zone.width / 2 - 5.5)
            z = zone.start + zone.length * fraction + side * 4
            _brick(props, f"Buttress{side}_{i}", (x, 6.2, z), (6, 13, 8), "899996", roll=-side * 10)
            part(props, f"Coping{side}_{i}", (x + side * 1.2, 12.6, z), (6.5, 1.9, 8.7), "C3CEAA")
    for i, (x, fz, h) in enumerate(
        (
            (-35, 0.077, 9),
            (42, 0.14, 13),
            (48, 0.24, 4),
            (-48, 0.34, 9),
            (52, 0.46, 8.5),
            (-57, 0.61, 5.2),
            (48, 0.72, 12.2),
            (-47, 0.84, 8.2),
            (58, 0.91, 4.1),
        )
    ):
        dz = fz * zone.length
        _instrument(props, x, zone.start + dz, h, broken=(i % 3 == 2))
        _stone(props, "MossTalus", x - 4, zone.start + dz + 3, 4.7, 1.4, 2.4, 18)
    x, z = -57, zone.start + zone.length * 0.76
    crane = model(props, "CalibrationArm")
    part(crane, "Pedestal", (x, 1.45, z), (12, 2.9, 10), "768E89")
    for side in (-1, 1):
        beam(
            crane,
            f"GantryLeg{side}",
            (x + side * 4.2, 2.9, z),
            (x + side * 1.2, 20, z),
            2.2,
            3.4,
            "4F6969",
            "metal",
        )
    _wheel(crane, "BrassTransit", x, 22.5, z - 2, 6.2, "E7AF49", "78603D")
    beam(crane, "Pointer", (x - 1.3, 19.8, z - 3), (x + 5.9, 31, z - 3), 1.2, 0.92, "FFF1AE")
    part(crane, "TrimWeight", (x - 2.8, 17.6, z - 3.1), (3, 3, 2), "379788", roll=40)
    for _ in range(19):
        x = rng.choice((-1, 1)) * rng.uniform(27, zone.width / 2 - 6)
        z = zone.start + rng.uniform(6, zone.length - 12)
        _oval(props, "ClumpBed", x, z, 4.5, 3, "92BF5F", yaw=rng.randrange(180))
        _tuft(
            props,
            x,
            z,
            rng.choice(("7AA756", "91BB60", "C8D872")),
            rng.uniform(1, 2.5),
            rng.randrange(180),
        )


def _broadleaf(parent, x, z, height, yaw, base=0, *, cast_shadow=True):
    scale = height / 17
    blender_asset(parent, "BlockBroadleaf", (x, base, z), yaw, (scale, scale, scale), cast_shadow=cast_shadow)
    if base == 0:
        _hull(
            parent,
            "BroadleafTrunkCollision",
            (x, height * 0.25, z),
            (2.08 * scale, height * 0.5, 2.13 * scale),
            yaw,
        )


def _grove(field, zone, rng):
    woods = model(field, "RibbonleafClearings")
    creek = model(field, "RelayBrook")
    # Each reach has its own bend. Broad joints hide the seam between angled sheets.
    brook_z = min(76, zone.length * 0.30)
    knots = [
        (x * zone.width / 2, brook_z + dz)
        for x, dz in ((-1.01, 7), (-0.67, -4), (-0.27, 1), (0, -1), (0.32, -6), (0.61, 3), (1.01, -5))
    ]
    for i, ((x0, z0), (x1, z1)) in enumerate(pairwise(knots)):
        x, z = (x0 + x1) / 2, zone.start + (z0 + z1) / 2
        dx, dz = x1 - x0, z1 - z0
        yaw = -math.degrees(math.atan2(dz, dx))
        length = math.hypot(dx, dz)
        _mark(creek, f"Bank{i}", x, z, length + 2.2, 9.4, "A3C685", yaw=yaw, y=0.058)
        _mark(creek, f"Reach{i}", x, z, length + 2, 7.1, "52BFBA", yaw=yaw, y=0.11)
        _mark(creek, f"Current{i}", x - 2, z + 1, min(10, length / 2), 0.42, "A9ECE0", yaw=yaw, y=0.165)
    for j, dz in enumerate((-3.3, 0.1, 3.5)):
        part(
            creek,
            f"SteppingStone{j + 1}",
            ((j % 2 - 0.5) * 1.4, 0.16, zone.start + brook_z - 1 + dz),
            (11.5 - j % 2, 0.32, 3.42),
            "CDD4B6",
            yaw=(-1) ** j * 3,
        )
    # Foreground trees stand well inside the tall perimeter. The outside
    # ranks overlap in perspective with brighter crowns beside the brook.
    clusters = (
        (-0.42, 0.075, 4),
        (0.51, 0.145, 5),
        (-0.71, 0.22, 5),
        (0.71, 0.30, 4),
        (-0.49, 0.38, 4),
        (0.48, 0.49, 5),
        (-0.82, 0.51, 4),
        (0.83, 0.64, 5),
        (-0.48, 0.72, 5),
        (0.55, 0.84, 4),
        (-0.78, 0.90, 4),
        (0.83, 0.93, 3),
    )
    for index, (fx, fz, count) in enumerate(clusters):
        cx, cz = fx * zone.width / 2, fz * zone.length
        clearing = model(woods, f"Coppice{index + 1}")
        for j, (dx, dz) in enumerate(((-9, -7), (5, 1), (-1, 14), (12, 17), (7, -13))[:count]):
            x, local_z = cx + dx, cz + dz
            while any(math.hypot(x - px, local_z - pz) < 13 for px, pz in zone.pockets):
                x += math.copysign(1.5, cx)
            z = zone.start + local_z
            _oval(clearing, "LeafLitter", x, z, 12.8, 14.5, "6DBB63", yaw=rng.randrange(180))
            _broadleaf(clearing, x, z, rng.uniform(16, 25), 90 * ((index + j) % 4) + rng.randint(-8, 8))
        px = cx + (15 if cx < 0 else -15)
        z = zone.start + cz - 7
        part(
            clearing,
            "NurseLog",
            (px, 1.2, z),
            (6.9, 1.9, 2),
            "805F47",
            "wood",
            shape="cylinder",
            yaw=34,
            collide=False,
        )
        for j in range(3):
            _tuft(clearing, px + j - 3, z + 2 * j, "B6CD67", 2, 35 * j)
    # The split tree holds a brass signal lantern in the fork. It rises above the ordinary crowns.
    relay = model(woods, "SplitCrownRelay")
    x, z = 32, zone.start + zone.length - 15
    _broadleaf(relay, x, z, 38, -16)
    for side in (-1, 1):
        beam(
            relay,
            f"Crossarm{side}",
            (x, 18.5, z - 2.1),
            (x + side * 5.1, 23, z - 2.1),
            0.9,
            0.98,
            "BE9749",
            "metal",
        )
    beam(relay, "Suspension", (x - 4.9, 22.9, z - 2.1), (x - 4.9, 19.4, z - 2.1), 0.26, 0.26, BRASS)
    part(
        relay,
        "SignalPearl",
        (x - 4.9, 17.9, z - 2.1),
        (2.2, 2.2, 2),
        "9BEEE1",
        "neon",
        roll=45,
        collide=False,
    )


def _palm(parent, x, z, height, yaw):
    scale = height / 15.77
    blender_asset(parent, "BlockPalm", (x, 0, z), yaw, (scale, scale, scale))
    _hull(
        parent, "PalmStemCollision", (x, 2.6 * scale, z), (1.42 * scale, 5.2 * scale, 1.42 * scale), yaw
    )


def _basin(field, zone, rng):
    camp = model(field, "SunSurveyCamps")
    pool = model(field, "WestOasis")
    px, pz = -57, zone.start + 63
    _oval(pool, "Bank", px, pz, 50, 36, "CBAC6F", yaw=14)
    _oval(pool, "Shore", px, pz, 47, 33, "93CFAB", yaw=14, y=0.102)
    _oval(pool, "Basin", px, pz, 44, 30, "55BBBC", yaw=14, y=0.163)
    for dx, dz in ((-4, -6), (6, 4), (-9, -1)):
        _mark(pool, "WaterRibbon", px + dx, pz + dz, 4.6, 0.37, "B4E6CC", yaw=-12, y=0.223)
    for j, (dx, dz, h) in enumerate(
        ((-22, -5, 18), (-9, 15, 20), (5, 16, 18), (20, 9, 19), (-19, 9, 14))
    ):
        _palm(pool, px + dx, pz + dz, h, 25 + 70 * j)
    # The two front shelters frame the first clearing at an avatar-height camera.
    # Their drawn ropes are part of their 12.44 × 12.52 footprint, including yaw.
    blender_asset(camp, "GlacierSurveyTent", (-21.7, 0, zone.start + 30), -19)
    _stone(camp, "SunTalus", -30.4, zone.start + 23, 7.5, 2.7, 5.1, -21)
    beam(
        camp,
        "ObliqueSurveyRod",
        (-33, 0.7, zone.start + 22.4),
        (-28.7, 7.2, zone.start + 20.2),
        0.49,
        0.49,
        "966A48",
        "wood",
    )
    beam(
        camp,
        "SurveyRodTip",
        (-28.7, 7.2, zone.start + 20.2),
        (-28.1, 8.1, zone.start + 19.9),
        0.53,
        0.53,
        BRASS,
        "metal",
    )
    for n, (x, dz, yaw) in enumerate(((22.6, 25, 22), (-42, 232, 17))):
        g = model(camp, f"FieldCamp{n + 1}")
        blender_asset(g, ("EmberSurveyTent", "GlacierSurveyTent")[n], (x, 0, zone.start + dz), yaw)
        for j in range(3):
            cx, z = x + 5 + 2.45 * j, zone.start + dz + 5 - (j % 2) * 2
            _oval(g, "JarShadow", cx, z, 2.1, 2.1, "D9B777")
            ellipsoid(g, "StorageJar", (cx, 1.35, z), (2.4, 2.65, 2.35), ("D68E63", "C67E58")[j % 2])
            disc(g, "JarNeck", cx, 2.63, z, 1.32, 0.35, "9A6951")
    for j, (x, dz) in enumerate(
        ((-33, 49), (-61, 54), (58, 85), (47, 94), (-60, 195), (62, 252), (-57, 331))
    ):
        if j % 3 == 0:
            _palm(camp, x, zone.start + dz, 13 + j / 2, 40 * j + 23)
            continue
        cactus = model(camp, "CandelabraCactus")
        z = zone.start + dz
        part(cactus, "Stem", (x, 3.8, z), (2.5, 7.6, 2.5), "5F9C76", yaw=12 * j)
        for hand in (-1, 1):
            part(
                cactus,
                "Shoulder",
                (x + hand * 1.8, 3 + hand, z),
                (2.2, 1.25, 1.4),
                "6CAD80",
                collide=False,
            )
            part(
                cactus,
                "Arm",
                (x + hand * 2.65, 4.15 + hand, z),
                (1.45, 3.45, 1.45),
                "80B477",
                collide=False,
            )
    for j in range(8):
        x = (-1 if j % 2 else 1) * rng.uniform(44, 68)
        z = zone.start + (j + 0.5) * zone.length / 8
        _stone(camp, "SunTalus", x, z, 6 + j % 3, 2 + (j % 4) * 1.25, 5, j * 27)
    for j, (fx, fz, h) in enumerate(
        (
            (0.59, 0.12, 21),
            (0.72, 0.14, 16),
            (-0.65, 0.36, 20),
            (-0.73, 0.38, 16),
            (0.68, 0.52, 19),
            (0.72, 0.55, 17),
            (-0.66, 0.68, 18),
            (0.64, 0.83, 17),
            (0.72, 0.85, 21),
        )
    ):
        _palm(camp, fx * zone.width / 2, zone.start + fz * zone.length, h, 43 * j)
    for j, (x, dz, h) in enumerate(((-17.3, 14, 9.3), (32, 83, 6.1), (-52, 148, 12.4))):
        m = model(camp, "BuriedSurveyColumn")
        z = zone.start + dz
        _brick(m, "Foot", (x, 0.75, z), (6, 1.5, 5.6), "CE9C6D", yaw=j * 13)
        _brick(m, "CarvedShaft", (x, h / 2 + 1.4, z), (3, h, 3.2), "DCB681", yaw=j * 13)
        part(m, "BrassInlay", (x, h + 0.8, z), (3.05, 0.52, 3.25), "ECC87C", yaw=j * 13)
    # A standing transit instrument makes the far threshold legible across the basin.
    transit = model(camp, "SolarTransitDial")
    x, z = -37, zone.start + zone.length - 21
    for i, (w, h, y) in enumerate(((13, 2.1, 1.05), (10, 2.6, 3.4), (6.5, 13, 11.2))):
        part(transit, f"Stone{i}", (x, y, z), (w, h, w), ("A57453", "D5A078", "BA8059")[i], yaw=6)
    _wheel(transit, "SolarWheel", x, 23, z, 8.2, "EDB74F", "956847")
    _wheel(transit, "InnerDial", x, 23, z - 0.7, 4.5, "F7D77D", "AE844E")
    beam(transit, "Gnomon", (x - 2, 20, z - 1.7), (x + 5.7, 30.5, z - 1.7), 0.95, 0.7, "685A55")


def _spruce(parent, x, z, height, yaw):
    scale = height / 18
    blender_asset(parent, "BlockFir", (x, 0, z), yaw, (scale, scale, scale))
    _hull(parent, "FirTrunkCollision", (x, 2.8 * scale, z), (1.8 * scale, 5.6 * scale, 1.8 * scale), yaw)


def _rime(field, zone, rng):
    timber = model(field, "AlpineSurvey")
    ice = model(field, "BlueIceCrossing")
    shore = model(timber, "EntryIceShelf")
    _oval(shore, "GlacialBed", -30.4, zone.start + 26, 18.5, 10.5, "779FB8", yaw=-24)
    _oval(shore, "ExposedBlueIce", -30.1, zone.start + 26.3, 15.9, 8.8, "94C5D6", yaw=-24, y=0.11)
    _stone(shore, "SnowTalus", -34.4, zone.start + 23.2, 7.3, 2.9, 5.4, 19)
    blender_asset(shore, "GlacialQuartz", (-30.2, 0, zone.start + 25), -17, (0.86, 0.88, 0.86))
    ice_z = min(104, zone.length * 0.34)
    _mark(ice, "ShallowIce", 0, zone.start + ice_z, zone.width - 1, 25, "ADD7EA", yaw=3)
    _mark(ice, "DeepIce", 0, zone.start + ice_z, zone.width - 2, 18, "91C4DE", yaw=3, y=0.12)
    for j in range(8):
        x = zone.width * (-0.44 + j * 0.125)
        _mark(
            ice,
            "IceGrain",
            x,
            zone.start + ice_z - x * 0.052 + (j % 3 - 1) * 2,
            8,
            0.31,
            "CCE9ED",
            yaw=3 + j % 3 * 4,
            y=0.185,
        )
    for j, (fx, fz) in enumerate(
        (
            (-0.43, 0.08),
            (0.49, 0.13),
            (-0.70, 0.25),
            (0.63, 0.32),
            (-0.64, 0.45),
            (0.72, 0.55),
            (-0.62, 0.66),
            (0.64, 0.76),
            (-0.77, 0.86),
            (0.74, 0.90),
        )
    ):
        cx, dz = fx * zone.width / 2, fz * zone.length
        glade = model(timber, f"FirGrove{j + 1}")
        for k, (ox, oz) in enumerate(((-7, -6), (7, 3), (1, 15))):
            _spruce(
                glade,
                cx + ox,
                zone.start + dz + oz,
                14 + rng.uniform(0, 7) + (j % 2) * 2,
                j * 39 + k * 29,
            )
        _stone(glade, "SnowTalus", cx + 10, zone.start + dz + 8, 5.5, 2.7, 6, j * 39)
    for j, (x, dz) in enumerate(((20.9, 26), (-22.6, 35), (45, 238), (-43, 322))):
        blender_asset(
            timber,
            ("GlacierSurveyTent", "EmberSurveyTent")[j % 2],
            (x, 0, zone.start + dz),
            22 if x > 0 else -28,
        )
    for j in range(12):
        side = -1 if j % 2 else 1
        x = side * (46 + (j * 13) % 25)
        z = zone.start + 15 + j * (zone.length - 36) / 11
        scale = 1.05 + (j % 3) * 0.14
        blender_asset(timber, "GlacialQuartz", (x, 0, z), j * 23, (scale, scale, scale))
    mast = model(timber, "GlacialAntenna")
    x, z = 35, zone.start + zone.length - 18
    part(mast, "Footing", (x, 1.75, z), (11, 3.5, 8), "8195A6")
    for hand in (-1, 1):
        beam(
            mast,
            f"Leg{hand}",
            (x + hand * 3.6, 3.5, z),
            (x + hand * 0.7, 25.5, z),
            1.5,
            2,
            "4C697A",
            "metal",
        )
        beam(mast, f"Horn{hand}", (x, 21.5, z), (x + hand * 7, 31, z), 1.45, 1.55, "77B8C8", "metal")
        part(mast, "Tip", (x + hand * 7.1, 31.4, z), (1.35, 2.8, 1.4), "AEEDF0", "neon", roll=-hand * 23)
    for j in range(4):
        wide = 3 - 0.5 * j
        beam(
            mast,
            f"Brace{j}",
            (x - wide, 6 + 4 * j, z),
            (x + wide - 0.45, 10 + 4 * j, z),
            0.55,
            0.72,
            "9FB6BE",
            "metal",
        )
    part(mast, "Needle", (x, 30, z), (0.7, 15, 0.7), "CEAB70", "metal")


# ── Zones 5–10: parts-only kits ─────────────────────────────────────────────


def _clear(zone, x, z, radius=0.0):
    """Refuse a fixed prop on the fighting floor: pocket circles and the centre lane."""
    local = z - zone.start
    near = any(math.hypot(x - px, local - pz) < POCKET_CLEARANCE + radius for px, pz in zone.pockets)
    if near or abs(x) - radius < 10:
        raise ValueError(f"{zone.name}: fixed prop at ({x:.1f}, {z:.1f}) intrudes on the fighting floor")


def _perimeter(field, zone, rng):
    """Collision hull plus three stepped courses per bay along both long edges."""
    _, shadow, face, cap, _ = COLORS[zone.name]
    rim = model(field, "Perimeter")
    edge = zone.width / 2
    count = math.ceil(zone.length / 44)
    span = zone.length / count
    for side in (-1, 1):
        _hull(rim, f"Boundary{side}", (side * (edge + 1), 43, zone.start + zone.length / 2), (2.0, 88, zone.length))
        for i in range(count):
            z = zone.start + (i + 0.5) * span
            bay = model(rim, f"{'East' if side > 0 else 'West'}Bay{i + 1:02d}")
            low, mid, high = rng.uniform(13, 19), rng.uniform(29, 40), rng.uniform(50, 74)
            for name, inset, width, height, color, shift in (
                ("Retaining", 3.0, 6.0, low, face, 0.0),
                ("Terrace", 10.5, 9.0, mid, shadow, rng.uniform(-1.2, 1.2)),
                ("Crag", 22.0, 14.0, high, face, rng.uniform(-1.6, 1.6)),
            ):
                x = side * (edge + inset)
                block = _brick(bay, name, (x, height / 2, z + shift), (width, height, span + 0.1), color, collide=False)
                stud(block, ("Top", "Left" if side > 0 else "Right"))
                part(bay, name + "Cap", (x, height + 0.55, z + shift), (width + 0.7, 1.1, span + 0.3), cap, collide=False)


def _vent(parent, name, side, x, z, shadow, cap, glow):
    vent = model(parent, name)
    _brick(vent, "Housing", (x, 1.6, z), (4.4, 3.2, 7.5), shadow)
    for k in range(3):
        part(vent, f"Grate{k + 1}", (x, 3.33, z + (k - 1) * 2.2), (4.0, 0.25, 0.55), cap, "metal", collide=False)
    # The glowing slit faces the field; the floor in front stays plain.
    part(vent, "Glow", (x - side * 2.26, 1.7, z), (0.12, 0.7, 6.0), glow, "neon", collide=False)


def _banded_pillar(parent, name, x, z, height, body, band, cap):
    pillar = model(parent, name)
    _brick(pillar, "Plinth", (x, 0.8, z), (6.4, 1.6, 6.4), cap)
    y, k = 1.6, 0
    while y < height - 0.5:
        h = min(1.0 if k % 2 else 2.8, height - y)
        size = (4.7, h, 4.7) if k % 2 else (4.2, h, 4.2)
        course = part(pillar, f"Course{k + 1}", (x, y + h / 2, z), size, band if k % 2 else body)
        if not k % 2:
            stud(course, ("Front", "Back", "Left", "Right"))
        y, k = y + h, k + 1
    stud(part(pillar, "Capital", (x, height + 0.6, z), (5.6, 1.2, 5.6), cap, collide=False))


def _landmark_base(parent, zone, x, z, footprint, color):
    _clear(zone, x, z, footprint / 2)
    return _brick(parent, "Footing", (x, 2, z), (footprint, 4, footprint), color)


def _cinder(field, zone, rng):
    _, shadow, face, cap, accent = COLORS[zone.name]
    glow = GLOW[zone.name]
    works = model(field, "GeothermalWorks")
    edge = zone.width / 2
    vents = model(works, "EdgeVents")
    bays = math.ceil(zone.length / 44)
    for side in (-1, 1):
        for i in range(bays):
            if (i + (side + 1) // 2) % 2:
                continue
            x, z = side * (edge - 2.2), zone.start + (i + 0.5) * zone.length / bays + side * 3
            _clear(zone, x, z, 4)
            _vent(vents, f"Vent{side}_{i + 1}", side, x, z, shadow, cap, glow)
    pillars = model(works, "BandedPillars")
    for side in (-1, 1):
        for j, frac in enumerate((0.10, 0.31, 0.52, 0.73, 0.90)):
            x, z = side * (edge - 9.5), zone.start + zone.length * frac + side * 6
            _clear(zone, x, z, 3.2)
            _banded_pillar(pillars, f"Pillar{side}_{j + 1}", x, z, 14 + (j * 5 + side) % 8, face, accent, cap)
    # Cooled seams run only along the margins, away from where warnings land.
    seams = model(works, "CooledSeams")
    for side in (-1, 1):
        for j in range(4):
            x, z = side * (edge - 17), zone.start + (j + 0.6) * zone.length / 4.4
            _clear(zone, x, z, 2)
            _mark(seams, f"Seam{side}_{j + 1}", x, z, 2.4, 26, "3A3231", yaw=side * 4)
            _mark(seams, f"SeamCore{side}_{j + 1}", x, z, 0.7, 21, "7A4430", yaw=side * 4, y=0.09)
    for j in range(10):
        side = 1 if j % 2 else -1
        x, z = side * (edge - rng.uniform(4, 7)), zone.start + 18 + j * (zone.length - 36) / 9
        _clear(zone, x, z, 3)
        block = part(works, "BasaltBlock", (x, 1.1, z), (rng.uniform(3, 5), 2.6, rng.uniform(3, 5)), shadow, "slate",
                     yaw=rng.randrange(90), roll=rng.uniform(-8, 8))
        prop(block.find("Properties"), "bool", "CastShadow", "true")
    # A banded furnace stack marks the court end from the entrance.
    stack = model(works, "FurnaceStack")
    x, z = -(edge - 30), zone.start + zone.length - 26
    _landmark_base(stack, zone, x, z, 16, shadow)
    _brick(stack, "Firebox", (x, 7, z), (11, 6, 10), face)
    part(stack, "FireMouth", (x, 6, z - 5.06), (6, 3, 0.12), glow, "neon", collide=False)
    y = 10
    for k in range(5):
        _brick(stack, f"Flue{k + 1}", (x, y + 3.5, z), (6.5, 7, 6.5), (shadow, face)[k % 2])
        part(stack, f"Band{k + 1}", (x, y + 7.2, z), (7.3, 0.9, 7.3), accent, collide=False)
        y += 7.5
    part(stack, "Crown", (x, y + 0.7, z), (8.2, 1.4, 8.2), cap, collide=False)
    part(stack, "Ember", (x, y + 1.6, z), (5.2, 0.4, 5.2), glow, "neon", collide=False)


def _tank(parent, name, x, z, height, diameter, body, band, cap):
    tank = model(parent, name)
    part(tank, "Shell", (x, height / 2, z), (height, diameter, diameter), body, "metal", shape="cylinder", roll=90)
    for k, y in enumerate((height * 0.28, height * 0.72)):
        part(tank, f"Band{k + 1}", (x, y, z), (0.9, diameter + 0.5, diameter + 0.5), band, shape="cylinder", roll=90, collide=False)
    part(tank, "Lid", (x, height + 0.35, z), (0.7, diameter * 0.8, diameter * 0.8), cap, "metal", shape="cylinder", roll=90, collide=False)
    return tank


def _reclaim(field, zone, rng):
    _, shadow, face, cap, accent = COLORS[zone.name]
    glow = GLOW[zone.name]
    yard = model(field, "ReclamationWorks")
    edge = zone.width / 2
    # Green filter tanks and pipe racks line both walls.
    tanks = model(yard, "FilterTanks")
    racks = model(yard, "PipeRacks")
    fractions = (0.12, 0.31, 0.50, 0.69, 0.88)
    for side in (-1, 1):
        for j, frac in enumerate(fractions):
            x, z = side * (edge - 7), zone.start + zone.length * frac + side * 8
            _clear(zone, x, z, 5)
            tank = _tank(tanks, f"Tank{side}_{j + 1}", x, z, 13 + (j * 3 + side) % 5, 9, face, accent, cap)
            part(tank, "Gauge", (x - side * 4.56, 7, z), (0.14, 4.5, 1.1), glow, "neon", collide=False)
        for j, (a, b) in enumerate(zip(fractions, fractions[1:])):
            z = zone.start + zone.length * (a + b) / 2 + side * 8
            rack = model(racks, f"Rack{side}_{j + 1}")
            for end in (-1, 1):
                _clear(zone, side * (edge - 1.6), z + end * 22, 1)
                _brick(rack, f"Post{end}", (side * (edge - 1.6), 4.5, z + end * 22), (1.4, 9, 1.4), shadow)
            for k, y in enumerate((4.2, 7.4)):
                part(rack, f"Pipe{k + 1}", (side * (edge - 1.6), y, z), (46, 1.6, 1.6), accent if k else face, "metal",
                     shape="cylinder", yaw=90, collide=False)
    crates = model(yard, "SalvageStacks")
    for j in range(8):
        side = -1 if j % 2 else 1
        x, z = side * (edge - 17), zone.start + 30 + j * (zone.length - 60) / 7
        _clear(zone, x, z, 4)
        for k in range(1 + j % 3):
            w = 6 - k * 1.2
            _brick(crates, f"Crate{j + 1}_{k + 1}", (x + k * 0.5, 1.5 + k * 3, z), (w, 3, w + 1), (face, accent, shadow)[(j + k) % 3],
                   yaw=rng.randrange(-12, 12))
    # The purge tower answers the furnace stack on the opposite side.
    tower = model(yard, "PurgeTower")
    x, z = edge - 30, zone.start + zone.length - 26
    _landmark_base(tower, zone, x, z, 16, shadow)
    _brick(tower, "Core", (x, 21, z), (8, 34, 8), face)
    for k in range(4):
        y = 9 + k * 8
        part(tower, f"FilterHousing{k + 1}", (x, y, z), (10.5, 3.4, 3.4), accent, "metal", shape="cylinder", collide=False)
        part(tower, f"VentRing{k + 1}", (x, y + 2.6, z), (8.6, 0.4, 8.6), glow, "neon", collide=False)
    part(tower, "Cap", (x, 38.7, z), (10, 1.4, 10), cap, collide=False)


def _conductor_mast(parent, name, x, z, height, metal, brass, glow):
    mast = model(parent, name)
    _brick(mast, "Plinth", (x, 1, z), (5, 2, 5), "4A5262")
    part(mast, "Mast", (x, 2 + height / 2, z), (1.1, height, 1.1), metal, "metal")
    for k in range(1, 4):
        part(mast, f"Insulator{k}", (x, 2 + height * k / 4, z), (2.1, 0.55, 2.1), brass, collide=False)
    part(mast, "Crossarm", (x, 2 + height * 0.82, z), (6.5, 0.6, 0.6), metal, "metal", collide=False)
    part(mast, "Tip", (x, 3.6 + height, z), (0.8, 3.2, 0.8), glow, "neon", collide=False)


def _conductor(field, zone, rng):
    _, shadow, face, cap, brass = COLORS[zone.name]
    glow = GLOW[zone.name]
    terrace = model(field, "RelayTerrace")
    edge = zone.width / 2
    # Relay shields screen the entrance and recur at the field's middle bend.
    shields = model(terrace, "RelayShields")
    for k, (x, dz, yaw) in enumerate(((26, 16, -18), (-26, 16, 18), (edge - 16, 0.5 * zone.length, -70), (-(edge - 16), 0.5 * zone.length, 70))):
        z = zone.start + dz
        _clear(zone, x, z, 6)
        shield = model(shields, f"Shield{k + 1}")
        _brick(shield, "Emitter", (x, 0.6, z), (12, 1.2, 2.2), shadow, yaw=yaw)
        panel = part(shield, "Panel", (x, 5.2, z), (11, 8, 0.45), glow, yaw=yaw)
        prop(panel.find("Properties"), "float", "Transparency", 0.45)
        prop(panel.find("Properties"), "bool", "CastShadow", "false")
        part(shield, "Rail", (x, 9.5, z), (11.6, 0.6, 0.8), brass, "metal", yaw=yaw, collide=False)
    masts = model(terrace, "LightningConductors")
    for side in (-1, 1):
        for j in range(6):
            x, z = side * (edge - 8), zone.start + (j + 0.5) * zone.length / 6 + side * 10
            _clear(zone, x, z, 3)
            _conductor_mast(masts, f"Conductor{side}_{j + 1}", x, z, 26 + (j * 7 + side) % 9, "8E98A6", brass, glow)
            _mark(masts, f"GroundStrap{side}_{j + 1}", side * (edge - 4), z, 7, 0.6, brass)
    # Flush terrace bands trace the floor margin without anything to snag on.
    for side in (-1, 1):
        for j in range(4):
            x, z = side * (edge - 20), zone.start + (j + 0.5) * zone.length / 4
            _clear(zone, x, z, 3)
            _mark(terrace, f"TerraceBand{side}_{j + 1}", x, z, 5, zone.length / 4 - 30, face)
    crown = model(terrace, "RelayCrown")
    x, z = -(edge - 30), zone.start + zone.length - 26
    _landmark_base(crown, zone, x, z, 14, shadow)
    for dx, dz in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        beam(crown, f"Leg{dx}_{dz}", (x + dx * 5.5, 4, z + dz * 5.5), (x + dx * 1.4, 36, z + dz * 1.4), 1.1, 1.1, "8E98A6", "metal")
    for k, y in enumerate((14, 24, 32)):
        part(crown, f"Ring{k + 1}", (x, y, z), (9.5 - k * 2.4, 0.6, 9.5 - k * 2.4), brass, collide=False)
    part(crown, "Rod", (x, 42, z), (0.9, 12, 0.9), brass, "metal", collide=False)
    part(crown, "Spark", (x, 48.6, z), (1.6, 1.6, 1.6), glow, "neon", roll=45, collide=False)


def _fixture(field, zone, rng):
    """Labeled greybox for zones 8–10. Replace from footage or an owner decision."""
    base, shadow, face, cap, accent = COLORS[zone.name]
    glow = GLOW[zone.name]
    kit = model(field, "GreyboxFixture")
    edge = zone.width / 2
    label = model(kit, "FixtureLabel")
    _clear(zone, -30, zone.start + 8, 6)
    for dx in (-10, 10):
        part(label, f"Post{dx}", (-30 + dx, 3.4, zone.start + 8), (0.8, 6.8, 0.8), shadow)
    # Read from the field entrance; hidden before the next region's signs compete.
    sign(label, "Board", (-30, 7.6, zone.start + 8), (22, 3.4), f"FIXTURE · {zone.title.upper()}", "2E2A30", "F4EFE6",
         max_distance=120)
    blocks = model(kit, "EdgeBlocks")
    bays = math.ceil(zone.length / 44)
    for side in (-1, 1):
        for i in range(bays):
            x, z = side * (edge - 5), zone.start + (i + 0.5) * zone.length / bays
            _clear(zone, x, z, 4)
            h = 6 + (i * 5 + side) % 7
            _brick(blocks, f"Block{side}_{i + 1}", (x, h / 2, z), (7, h, 12), (face, shadow)[i % 2])
            part(blocks, f"Key{side}_{i + 1}", (x - side * 3.56, h - 1.2, z), (0.14, 0.9, 6), glow, "neon", collide=False)
    identity = model(kit, {"BulwarkSpan": "Buttresses", "MeridianReach": "SurveyPosts", "SealSpire": "SealPylons"}[zone.name])
    for side in (-1, 1):
        for j, frac in enumerate((0.16, 0.38, 0.62, 0.84)):
            x, z = side * (edge - 14), zone.start + zone.length * frac + side * 5
            _clear(zone, x, z, 4)
            if zone.name == "BulwarkSpan":
                _brick(identity, f"Buttress{side}_{j + 1}", (x + side * 2, 7, z), (5, 15, 7), face, roll=-side * 12)
            elif zone.name == "MeridianReach":
                part(identity, f"Post{side}_{j + 1}", (x, 6, z), (1.2, 12, 1.2), shadow)
                disc(identity, f"Ring{side}_{j + 1}", x, 12.3, z, 4.2, 0.4, accent)
                part(identity, f"Lamp{side}_{j + 1}", (x, 13, z), (0.9, 0.9, 0.9), glow, "neon", roll=45, collide=False)
            else:
                _brick(identity, f"Pylon{side}_{j + 1}", (x, 9, z), (4, 18, 4), face)
                part(identity, f"Seal{side}_{j + 1}", (x - side * 2.06, 12, z), (0.12, 3, 3), glow, "neon", collide=False)
    landmark = model(kit, "LandmarkFixture")
    side = 1 if zone.name == "MeridianReach" else -1
    x, z = side * (edge - 30), zone.start + zone.length - 26
    _landmark_base(landmark, zone, x, z, 14, shadow)
    _brick(landmark, "Volume", (x, 19, z), (10, 30, 10), face)
    part(landmark, "Cap", (x, 34.6, z), (11, 1.2, 11), cap, collide=False)
    sign(landmark, "Label", (x, 8, z - 5.2), (9, 1.6), "LANDMARK FIXTURE", "2E2A30", "F4EFE6", max_distance=80)


def _islands(field, zone, rng):
    """One prop cluster across from each pocket, filling the far side of the floor."""
    _, shadow, face, cap, accent = COLORS[zone.name]
    glow = GLOW[zone.name]
    group = model(field, "FarSideIslands")
    for i, (px, dz) in enumerate(zone.pockets, 1):
        side = -1 if px > 0 else 1
        x, z = side * 74, zone.start + dz + (i - 2) * 6
        _clear(zone, x, z, 11)
        island = model(group, f"Island{i}")
        _mark(island, "Apron", x, z, 16, 20, shadow, yaw=side * 6)
        if zone.name == "CinderWorks":
            for k, (ox, oz) in enumerate(((-3.5, -5), (3.5, -4))):
                _banded_pillar(island, f"Pillar{k + 1}", x + ox, z + oz, 11 + 4 * k, face, accent, cap)
            _vent(island, "Vent", side, x - side * 2, z + 5.5, shadow, cap, glow)
        elif zone.name == "ReclaimYard":
            _tank(island, "TankA", x + side * 2, z - 3.5, 12, 7.5, face, accent, cap)
            _tank(island, "TankB", x - side * 4, z + 4.5, 8, 5.5, face, accent, cap)
            _brick(island, "Crate", (x + side * 4.5, 1.5, z + 6), (4, 3, 4.5), accent, yaw=rng.randrange(-15, 15))
        elif zone.name == "ConductorTerrace":
            _conductor_mast(island, "Conductor", x + side * 3, z, 22, "8E98A6", accent, glow)
            panel = part(island, "Shield", (x - side * 3.5, 4.8, z), (0.45, 7.5, 10), glow)
            prop(panel.find("Properties"), "float", "Transparency", 0.45)
            prop(panel.find("Properties"), "bool", "CastShadow", "false")
            _brick(island, "Emitter", (x - side * 3.5, 0.6, z), (2.2, 1.2, 11), shadow)
        else:
            _brick(island, "BlockA", (x + side * 2, 4, z - 3), (7, 8, 7), face)
            _brick(island, "BlockB", (x - side * 3, 2.5, z + 4.5), (6, 5, 6), shadow)
            part(island, "Key", (x - side * 1.56, 6.5, z - 3), (0.14, 0.9, 5), glow, "neon", collide=False)


KITS = {
    "CalibrationYard": _yard,
    "RelayGrove": _grove,
    "SunwellBasin": _basin,
    "RimeArray": _rime,
    "CinderWorks": _cinder,
    "ReclaimYard": _reclaim,
    "ConductorTerrace": _conductor,
    "BulwarkSpan": _fixture,
    "MeridianReach": _fixture,
    "SealSpire": _fixture,
}


_OVERRIDES_APPLIED = False


def _apply_zone_overrides():
    """Fold each late-zone module's palette and battlement into the shared tables once."""
    global _OVERRIDES_APPLIED
    if _OVERRIDES_APPLIED:
        return
    COLORS.update(world_zones.overrides("FIELD_COLORS"))
    GLOW.update(world_zones.overrides("FIELD_GLOW"))
    BATTLEMENTS.update(world_zones.overrides("BATTLEMENT"))
    _OVERRIDES_APPLIED = True


def build_field(field, zone):
    # The pockets carry spawn markers (world_figures). Their centers and the
    # clear center lane are shared with the gameplay specification.
    _apply_zone_overrides()

    def hook(attr, default=None):
        return world_zones.hook(zone.name, attr, default)

    color, _, _, _, _ = COLORS[zone.name]
    floor_builder = hook("floor")
    if floor_builder:
        floor_builder(field, zone)
    else:
        floor = plate(
            field, "Floor", 0, zone.start + zone.length / 2, zone.width, zone.length, color, "plastic"
        )
        stud(floor)
    pockets = model(field, "Pockets")
    for i, (x, dz) in enumerate(zone.pockets, 1):
        pocket = model(pockets, f"Pocket{i}")
        marker = part(pocket, "Clearing", (x, 0.05, zone.start + dz), (1, 0.1, 1), color, collide=False)
        prop(marker.find("Properties"), "float", "Transparency", 1)
    rng = random.Random(zone.start)
    perimeter = hook("perimeter")
    if perimeter:
        perimeter(field, zone, rng)
    elif zone.name in BATTLEMENTS:
        _escarpment(field, zone, rng)
    else:
        _perimeter(field, zone, rng)
    hook("field_kit", KITS[zone.name])(field, zone, rng)
    islands = hook("islands")
    if islands:
        islands(field, zone, rng)
    elif zone.name not in BATTLEMENTS:
        _islands(field, zone, rng)
    hook("entrance", _entrance)(field, zone)
