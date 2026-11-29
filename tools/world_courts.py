"""The ten expedition courts, their reward fixtures and onward gates.

Courts 1–4 use the painted Blender battlements and gates. Courts 5–10 build the
same layout from parts. The tenth court's exit is reserved and sealed.
"""

import math
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from itertools import pairwise

import world_zones
from blender_block_gates import GATES, Gate
from build_review_world import attributes, disc, model, part, plate, prop
from world_art import beam as spatial_beam
from world_art import blender_asset, ellipsoid, sign, stud


@dataclass(frozen=True)
class CourtKit:
    ground: str
    ground_material: str
    slabs: tuple[str, ...]
    stone: str
    shadow: str
    cap: str
    metal: str
    light: str
    plant: str
    destination: str
    gate_height: int


KITS = {
    "CalibrationYard": CourtKit(
        "95C65E",
        "grass",
        ("CAD1C4", "C2CBC1", "C7CEBE", "CDD2C4"),
        "A7ABAE",
        "727F89",
        "CED3C5",
        "C29859",
        "D0F587",
        "93CC58",
        "Relay Grove",
        29,
    ),
    "RelayGrove": CourtKit(
        "69AC5F",
        "grass",
        ("A8BBB1", "B0BEB0", "ABBCAE", "B5C1B3"),
        "78958B",
        "485F62",
        "B5C5A3",
        "AD8256",
        "8AF9C8",
        "61AC69",
        "Sunwell Basin",
        32,
    ),
    "SunwellBasin": CourtKit(
        "E4B877",
        "sand",
        ("E3C38F", "EACE9C", "E4C797", "E9CB96"),
        "CE9862",
        "936544",
        "F0D59B",
        "C48A42",
        "FFF187",
        "C17E53",
        "Rime Array",
        34,
    ),
    "RimeArray": CourtKit(
        "DFEDF4",
        "snow",
        ("BCD3DD", "C0D7DF", "B6CCD9", "C9DFE5"),
        "92ADBF",
        "5B768B",
        "E7F1EF",
        "7996A7",
        "9DF6FF",
        "D6E9F1",
        "Cinder Works",
        36,
    ),
    # Zones 5–10. Mid and dark paving keeps the largest red warnings readable.
    "CinderWorks": CourtKit(
        "4A4547",
        "concrete",
        ("6A6361", "716967", "666060", "6E6664"),
        "5E5350",
        "342D2C",
        "8C7D72",
        "B8733A",
        "FF8A3D",
        "C4622F",
        "Reclamation Yard",
        38,
    ),
    "ReclaimYard": CourtKit(
        "6D726D",
        "concrete",
        ("8D918E", "959995", "8A8F8B", "92968F"),
        "7E837D",
        "4C514D",
        "B3B8B0",
        "6E8F55",
        "8BEA52",
        "5E9E3C",
        "Conductor Terrace",
        40,
    ),
    "ConductorTerrace": CourtKit(
        "5A626F",
        "concrete",
        ("737B88", "7A828F", "707886", "788090"),
        "6F7888",
        "3F4655",
        "BCC4CF",
        "D7B159",
        "74E8FF",
        "4F8FA6",
        "Bulwark Span",
        42,
    ),
    "BulwarkSpan": CourtKit(
        "756F67",
        "concrete",
        ("8E877E", "958E84", "8A837A", "928B81"),
        "8C857C",
        "58534D",
        "C2BBAF",
        "D9A441",
        "F5C04F",
        "A8875A",
        "Meridian Reach",
        42,
    ),
    "MeridianReach": CourtKit(
        "696C7B",
        "concrete",
        ("7F8193", "868899", "7C7E90", "838597"),
        "817F96",
        "4E4D5F",
        "C8C5DA",
        "8C7AD6",
        "B9A6FF",
        "6E6AA8",
        "Seal Spire",
        44,
    ),
    "SealSpire": CourtKit(
        "5E5963",
        "concrete",
        ("78727E", "7F7985", "75707B", "7C7682"),
        "776F7E",
        "49434F",
        "D3CADA",
        "BCA766",
        "F6E7A8",
        "9C8DA8",
        "Exit Reserved",
        46,
    ),
}

# Parts-built onward arches share the mesh gates' 28.8-stud opening and pier layout.
# Cinder's warm arch frames the green Reclamation Yard beyond it.
BLOCK_GATES = {
    "CinderWorks": Gate(None, 28.8, 56, "6A5A52", "3A302D", "8E7466", "D0703A", "FF9A4A"),
    "ReclaimYard": Gate(None, 28.8, 56, "7F857E", "4E534F", "A2A89F", "6FB043", "9BF06A"),
    "ConductorTerrace": Gate(None, 28.8, 58, "6F7888", "414858", "8F98A8", "D7B159", "7CEBFF"),
    "BulwarkSpan": Gate(None, 28.8, 58, "8C857C", "58534D", "A59D92", "D9A441", "F5C04F"),
    "MeridianReach": Gate(None, 28.8, 60, "817F96", "4E4D5F", "9E9BB3", "8C7AD6", "C2B2FF"),
    "SealSpire": Gate(None, 28.8, 60, "776F7E", "49434F", "958C9C", "BCA766", "F6E7A8"),
}


def beam(parent, name, start, end, width, depth, color, material="smooth", collide=False):
    """Keep the face and reveal of planar voussoirs aligned with the wall."""
    if start[2] != end[2]:
        return spatial_beam(parent, name, start, end, width, depth, color, material, collide)
    dx, dy = end[0] - start[0], end[1] - start[1]
    middle = ((start[0] + end[0]) / 2, (start[1] + end[1]) / 2, start[2])
    return part(
        parent,
        name,
        middle,
        (width, math.hypot(dx, dy), depth),
        color,
        material,
        roll=math.degrees(math.atan2(-dx, dy)),
        collide=collide,
    )


def floor_slab(parent, name, x, z, width, depth, color, top=0.10):
    """Only the underfloor collides, so joints and inlays cannot snag a runner."""
    return part(parent, name, (x, top - 0.10, z), (width, 0.20, depth), color, "concrete", collide=False)


def pave_court(parent, zone, kit, start):
    width, length = zone.court_width, zone.court_length
    stud(plate(parent, "Floor", 0, start + length / 2, width, length, kit.ground, kit.ground_material))
    paving = model(parent, "CutStoneApron")
    # The arena is a clipped stone island. The biome floor remains visible at its corners.
    pad_depth = length * 0.78
    approach = start + length * 0.535 - pad_depth / 2
    rows = max(7, round(pad_depth / 8.8))
    pitch = pad_depth / rows
    for row in range(rows):
        end_distance = min(row, rows - row - 1)
        inset = max(0, 3 - end_distance) * 2.5
        span = width * 0.74 - 2 * inset
        z = approach + (row + 0.5) * pitch
        floor_slab(paving, f"JointBed{row + 1}", 0, z, span, pitch + 0.03, kit.shadow, 0.055)
        # Offset the perpends by half a slab on alternate courses.
        tile = 13
        boundaries = [-span / 2]
        x = -span / 2 + (tile / 2 if row % 2 else tile)
        while x < span / 2 - 2:
            boundaries.append(x)
            x += tile
        boundaries.append(span / 2)
        for column, (left, right) in enumerate(pairwise(boundaries)):
            color = kit.slabs[(row * 7 + column * 3 + row // 2) % len(kit.slabs)]
            x = (left + right) / 2
            if zone.name == "RimeArray" and math.hypot(x, z - start - 0.55 * length) < 23:
                # Exposed blue slate keeps the guardian's warning readable against snow.
                color = ("879FAB", "92AAB5", "8EA5B1")[(row + column) % 3]
            flag = floor_slab(
                paving,
                f"Flag{row + 1}_{column + 1}",
                x,
                z,
                right - left - 0.10,
                pitch - 0.10,
                color,
            )
            stud(flag)
        for side in (-1, 1):
            floor_slab(
                paving, f"Edge{row + 1}_{side}", side * (span / 2 + 0.48), z, 0.9, pitch - 0.12, kit.cap, 0.11
            )


BATTLEMENTS = {
    "CalibrationYard": "YardBattlement",
    "RelayGrove": "GroveBattlement",
    "SunwellBasin": "MesaBattlement",
    "RimeArray": "IceBattlement",
}


def rim_pillar(parent, side, x, z, kit, zone_name, station):
    tower = model(parent, f"Waypost{station + 1}_{side}")
    broken = station == 1
    foot = stud(part(tower, "LowerPlinth", (x, 0.84, z), (8.5, 1.68, 8.3), kit.shadow))
    stud(foot, ("Front", "Back", "Left", "Right"))
    stud(part(tower, "UpperPlinth", (x, 2.03, z), (7.72, 0.84, 7.52), kit.stone))
    stud(part(tower, "BaseCourse", (x, 2.87, z), (7.10, 0.83, 7.02), kit.plant))
    lean = side * 9 if broken else side * (station - 1) * 2.3
    height = 8.7 if broken else 23 + (3.6 if (station + side) % 3 == 0 else 0)
    shaft = part(tower, "Shaft", (x, 3.32 + height / 2, z), (5.55, height, 5.40), kit.stone, roll=lean)
    stud(shaft, ("Front", "Back", "Left", "Right"))
    top_x = x - math.sin(math.radians(lean)) * height / 2
    crown = height + 3.36
    stud(part(tower, "Capital", (top_x, crown, z), (7.32, 1.32, 7.13), kit.cap, roll=lean))
    if broken:
        fallen = part(
            tower,
            "FallenDrum",
            (x + side * 4.25, 2.1, z - 4.8),
            (4.35, 5.55, 4.7),
            kit.stone,
            yaw=side * 17,
            roll=side * 28,
        )
        stud(fallen, ("Top", "Front", "Left", "Right"))
        return
    course = part(tower, "CrownCourse", (top_x, crown + 0.87, z), (7.47, 0.68, 7.29), kit.plant, roll=lean)
    stud(course, ("Top", "Front", "Left", "Right"))
    if zone_name == "CinderWorks":
        # Ember bands ring the shaft, following its lean.
        for k in range(1, 5):
            t = height * (k / 5 - 0.5)
            at = (x - math.sin(math.radians(lean)) * t, 3.32 + height / 2 + math.cos(math.radians(lean)) * t, z)
            part(tower, f"HeatBand{k}", at, (5.95, 0.85, 5.8), kit.plant, roll=lean, collide=False)
    elif zone_name == "ReclaimYard":
        part(tower, "FilterRing", (x, 3.32 + height * 0.55, z), (6.0, 1.3, 5.85), kit.light, "neon", roll=lean, collide=False)
    elif zone_name == "ConductorTerrace":
        part(tower, "ConductorRod", (top_x, crown + 5.2, z), (0.7, 8, 0.7), kit.metal, "metal", collide=False)
        part(tower, "RodTip", (top_x, crown + 9.7, z), (0.9, 1.2, 0.9), kit.light, "neon", collide=False)
    if zone_name == "RimeArray":
        stud(part(tower, "Snowlip", (top_x - 0.21, crown + 1.33, z + 0.1), (7.68, 0.38, 7.47), kit.cap, roll=lean))
    elif zone_name == "RelayGrove" and station == 2:
        for i in range(2):
            beam(
                tower,
                f"Ivy{i}",
                (top_x - 1 + i * 2, crown + 0.79, z - 3.22),
                (top_x - 0.65 + i * 1.3, crown - 4.45 + i, z - 3.3),
                0.35,
                0.42,
                kit.plant,
            )


def bay_heights(j, side):
    retaining = 30 + ((j * 5 + side * 3) % 11)
    battlement = retaining + 13 + ((j * 7 + side) % 9)
    ridge = battlement + 9 + ((j * 3 + side * 2) % 12)
    return retaining, battlement, ridge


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
            # Three overlapping square profiles enclose the room. Only the
            # nearest retaining course participates in walking and targeting.
            retaining = part(
                wall, f"LowerGallery{side}_{j}", (x, low / 2 - 0.3, z), (6.2, low + 0.6, pitch + 0.06), kit.stone
            )
            stud(retaining, ("Left" if side == 1 else "Right",))
            stud(part(wall, f"GalleryCap{side}_{j}", (x, low + 0.57, z), (7.28, 1.14, pitch + 0.16), kit.plant))
            # Square buttresses cut deep shadows across long masonry faces.
            rib = part(
                wall,
                f"GalleryRib{side}_{j}",
                (x - side * 3.25, low * 0.405, z - pitch * 0.29),
                (4.2, low * 0.81, 4.85),
                kit.shadow,
            )
            stud(rib, ("Top", "Left", "Right", "Front"))
            stud(
                part(
                    wall,
                    f"RibCap{side}_{j}",
                    (x - side * 3.25, low * 0.81 + 0.42, z - pitch * 0.29),
                    (4.87, 0.85, 5.48),
                    kit.plant,
                )
            )
            if zone.name in BATTLEMENTS:
                blender_asset(
                    wall,
                    BATTLEMENTS[zone.name],
                    (side * (width / 2 + 14.3), 0, z),
                    side * 90,
                    ((pitch + 0.6) / 32, high / 32, 1.12),
                )
            else:
                mid_x = side * (width / 2 + 14.3)
                body = part(wall, f"Battlement{side}_{j}", (mid_x, high / 2, z), (15.6, high, pitch + 0.6),
                            (kit.stone, kit.shadow)[j % 2], collide=False)
                stud(body, ("Top", "Left" if side == 1 else "Right"))
                part(wall, f"BattlementCap{side}_{j}", (mid_x, high + 0.6, z), (16.4, 1.2, pitch + 0.8), kit.cap, collide=False)
                for k in (-1, 1):
                    # Square merlons break the parapet line.
                    stud(part(wall, f"Merlon{side}_{j}_{k}", (mid_x - side * 4, high + 2.6, z + k * pitch * 0.25),
                              (4.2, 2.8, pitch * 0.22), kit.stone, collide=False))
            far_x = side * (width / 2 + 28.6)
            rear = part(
                wall,
                f"RearCrag{side}_{j}",
                (far_x, back / 2 - 0.8, z),
                (18.8, back + 1.6, pitch + 0.19),
                kit.shadow,
                collide=False,
            )
            stud(rear, ("Left" if side == 1 else "Right", "Front", "Back"))
            cap = part(
                wall,
                f"RearTurf{side}_{j}",
                (far_x, back + 0.83, z),
                (19.8, 1.66, pitch + 0.27),
                kit.plant,
                collide=False,
            )
            stud(cap)
        for station, frac in enumerate((0.24, 0.50 + side * 0.04, 0.76)):
            x = width / 2 - 6.3 if station == 1 else width * 0.36
            rim_pillar(wall, side, side * x, start + length * frac, kit, zone.name, station)


def ridge_tree(parent, x, base_y, z, height, hanging):
    tree = model(parent, "CrownedRelayTree" if hanging else "TerraceTree")
    scale = height / 17
    blender_asset(tree, "BlockBroadleaf", (x, base_y, z), 0 if hanging else int(z) % 3 * 90, (scale, scale, scale))
    if hanging:
        for i, (dx, dz, top, drop) in enumerate(
            ((-3, -0.7, 10, 4), (-1.5, 0.5, 9.7, 5), (2.2, 0.8, 10, 3.5), (3.1, -0.4, 10.3, 5))
        ):
            tip = (x + dx * scale, base_y + top * scale, z + dz * scale)
            seed = (tip[0] + 0.28 * scale, tip[1] - drop * scale, tip[2] + 0.24 * scale)
            beam(tree, f"Tendril{i}", tip, seed, 0.14 * scale, 0.18 * scale, "60905E")
            ellipsoid(tree, f"Seed{i}", seed, (0.48 * scale, 0.76 * scale, 0.48 * scale), "BBDE90")


def outline(parent, zone_name, kit, i, x, y, z, height):
    """Distant silhouettes above the rim for the parts-built courts."""
    if zone_name == "CinderWorks":
        stud(part(parent, f"Chimney{i}", (x, y + height / 2, z), (5, height, 5), kit.shadow, collide=False), ("Front", "Left", "Right"))
        part(parent, f"ChimneyBand{i}", (x, y + height - 1.5, z), (5.6, 1, 5.6), kit.plant, collide=False)
        part(parent, f"ChimneyEmber{i}", (x, y + height + 0.15, z), (3.4, 0.3, 3.4), kit.light, "neon", collide=False)
    elif zone_name == "ReclaimYard":
        part(parent, f"Tank{i}", (x, y + height * 0.35, z), (height * 0.7, 11, 11), kit.stone, "metal",
             shape="cylinder", roll=90, collide=False)
        part(parent, f"TankBand{i}", (x, y + height * 0.5, z), (1.1, 11.6, 11.6), kit.plant, shape="cylinder", roll=90, collide=False)
    elif zone_name == "ConductorTerrace":
        part(parent, f"Mast{i}", (x, y + height * 0.7, z), (1.3, height * 1.4, 1.3), kit.metal, "metal", collide=False)
        part(parent, f"MastArm{i}", (x, y + height * 1.15, z), (7, 0.7, 0.7), kit.metal, "metal", collide=False)
        part(parent, f"MastTip{i}", (x, y + height * 1.4 + 1.4, z), (0.9, 2.8, 0.9), kit.light, "neon", collide=False)
    else:
        stud(part(parent, f"GreyboxMass{i}", (x, y + height / 2, z), (9, height, 9), kit.stone, collide=False), ("Front", "Left", "Right"))
        part(parent, f"GreyboxCap{i}", (x, y + height + 0.5, z), (9.8, 1, 9.8), kit.cap, collide=False)


def cliff_silhouettes(parent, zone, kit, start):
    edge, length = zone.court_width / 2, zone.court_length
    bays = max(3, math.ceil(length / 32))
    skyline = model(parent, "OuterSkyline")
    if zone.name in ("CalibrationYard", "RelayGrove"):
        grove = zone.name == "RelayGrove"
        placements = (
            (-1, 0.22, 16),
            (-1, 0.79, 31 if grove else 19),
            (1, 0.36, 19 if grove else 14),
            (1, 0.89, 16),
        )
    elif zone.name == "SunwellBasin":
        placements = ((-1, 0.24, 13), (1, 0.62, 21), (-1, 0.85, 25), (1, 0.90, 11))
    else:
        placements = ((-1, 0.18, 18), (1, 0.28, 15), (-1, 0.68, 22), (1, 0.84, 18), (-1, 0.93, 14))
    for i, (side, frac, height) in enumerate(placements):
        x = side * (edge + 24 + i % 3)
        z = start + length * frac
        y = bay_heights(min(bays - 1, int(bays * frac)), side)[2] + 1.55
        if zone.name == "SunwellBasin":
            # Broad flat steps, with a smaller last course and no repeated metal trim.
            for j, (w, d, h, c) in enumerate(
                ((19, 18, 0.48, kit.shadow), (15, 16, 0.36, kit.stone), (11, 13, 0.16, kit.cap))
            ):
                body = part(
                    skyline,
                    f"Sunmesa{i}_{j}",
                    (x + side * j * 0.79, y + h * height / 2, z + j * 0.6),
                    (w, h * height, d),
                    c,
                    collide=False,
                )
                stud(body, ("Top", "Left", "Right", "Front"))
                y += h * height
        elif zone.name == "RimeArray":
            scale = height / 18
            blender_asset(skyline, "BlockFir", (x, y, z), i % 4 * 90, (scale, scale, scale))
        elif zone.name not in BATTLEMENTS:
            outline(skyline, zone.name, kit, i, x, y, z, height)
        else:
            ridge_tree(skyline, x, y, z, height, zone.name == "RelayGrove" and i == 1)


def hidden_part(parent, name, pos, size=(0.25, 0.25, 0.25), collide=False):
    item = part(parent, name, pos, size, "FFFFFF", collide=collide)
    prop(item.find("Properties"), "float", "Transparency", 1)
    return item


def block_arch(gate, layout, z):
    """The mesh gates' pier, lintel and sign-mount layout, in plain parts. Hulls collide."""
    arch = model(gate, "BlockArch")
    half = layout.opening / 2
    top = layout.height - 10.5
    for side in (-1, 1):
        stud(part(arch, f"Foundation{side}", (side * (half + 4.65), 1.15, z), (9.3, 2.3, 9.0), layout.shadow, collide=False))
        part(arch, f"Plinth{side}", (side * (half + 4.5), 3.05, z), (9, 1.5, 8.5), layout.high, collide=False)
        for i, (lo, hi) in enumerate(((0, 0.21), (0.21, 0.46), (0.46, 0.73), (0.73, 1))):
            bottom = 3.8 + lo * (top - 3.8)
            h = (hi - lo) * (top - 3.8) - 0.085
            ashlar = part(
                arch,
                f"Ashlar{side}_{i + 1}",
                (side * (half + 4.51), bottom + h / 2, z),
                (8.86, h, 8.04),
                layout.high if i == 2 else layout.stone,
                collide=False,
            )
            stud(ashlar, ("Front", "Back"))
        part(arch, f"ShoulderBed{side}", (side * (half + 5.1), top + 0.525, z), (10.2, 1.05, 8.34), layout.high, collide=False)
        part(arch, f"Corbel{side}", (side * (half + 5.65), top + 1.775, z), (11.3, 1.45, 8.65), layout.stone, collide=False)
    bottom = layout.height - 8
    part(arch, "Soffit", (0, bottom + 0.56, z), (2 * (half + 10.2), 1.12, 7.25), layout.shadow, collide=False)
    width = 2 * (half + 10.85)
    cuts = (0, 0.17, 0.36, 0.64, 0.83, 1)
    for i, (a, b) in enumerate(pairwise(cuts)):
        lintel = part(
            arch,
            f"Lintel{i + 1}",
            ((a + b - 1) * width / 2, bottom + 4.11, z),
            ((b - a) * width - 0.085, 5.98, 8.12),
            layout.high if i in (1, 3) else layout.stone,
            collide=False,
        )
        stud(lintel, ("Front", "Back"))
    stud(part(arch, "CapSlab", (0, layout.height - 0.45, z), (2 * (half + 11.4), 0.9, 8.68), layout.cap, collide=False))
    for face in (-1, 1):
        part(arch, f"SignMount{face}", (0, layout.height - 4.22, z + face * 4.11), (20, 4.02, 0.17), layout.shadow, collide=False)


def forward_gate(parent, zone, kit, z, next_width):
    gate = model(parent, "ForwardGate")
    layout = GATES.get(zone.name) or BLOCK_GATES[zone.name]
    if layout.mesh:
        blender_asset(gate, layout.mesh, (0, 0, z))
    else:
        block_arch(gate, layout, z)
    edge = (max(next_width, zone.court_width) + 8) / 2
    half = layout.opening / 2
    soffit = layout.height - 8
    # Switchbacks in the flanking walls occupy the corners and leave the view
    # through the actual arch unobstructed, including on the way home.
    for side in (-1, 1):
        wing_start = half + 8.7
        span = (edge - wing_start) / 3
        for i, height in enumerate(
            (kit.gate_height * 0.97, kit.gate_height * 1.19, kit.gate_height * 1.48)
        ):
            x = side * (wing_start + (i + 0.5) * span)
            bend = z - (0, 2.6, 6.1)[i]
            depth = (6.4, 10.8, 16.4)[i]
            wing = part(
                gate, f"Wing{side}_{i}", (x, height / 2, bend), (span + 0.07, height, depth), kit.stone
            )
            stud(wing, ("Front", "Back", "Left", "Right"))
            stud(
                part(
                    gate,
                    f"Coping{side}_{i}",
                    (x, height + 0.72, bend),
                    (span + 0.16, 1.44, depth + 1.0),
                    kit.plant,
                )
            )
            if i:
                outer = x + side * span * 0.36
                extension = part(
                    gate,
                    f"ReturnButtress{side}_{i}",
                    (outer, height * 0.37, bend - depth / 2),
                    (4.7, height * 0.74, 5.4),
                    kit.shadow,
                )
                stud(extension, ("Front", "Left", "Right"))
                stud(
                    part(
                        gate,
                        f"ButtressCrown{side}_{i}",
                        (outer, height * 0.74 + 0.51, bend - depth / 2),
                        (5.33, 1.02, 5.95),
                        kit.plant,
                    )
                )
        hidden_part(
            gate, f"PierHull{side}", (side * (half + 4.5), soffit / 2, z), (9, soffit, 8.3), True
        )
        for face in (-1, 1):
            for k, h in enumerate((6.5, 13.5, 20.5)):
                x = side * (half + (3.55 if k == 1 else 2.30))
                part(
                    gate,
                    f"LiveRegister{side}_{face}_{k}",
                    (x, h, z + face * 4.19),
                    (1.18, 1.18, 0.12),
                    layout.register,
                    "neon",
                    collide=False,
                )
    hidden_part(gate, "LintelHull", (0, soffit + 4, z), (layout.opening + 18, 8, 7.25), True)
    sign(
        gate,
        "Destination",
        (0, layout.height - 4.25, z - 4.35),
        (19.2, 3.3),
        kit.destination.upper(),
        "35483D",
        "F0F4E6",
    )
    return gate


def reward_case(parent, z):
    chest = model(parent, "PostKOChestPreview")
    scale = 1.27
    hidden_part(chest, "Coffer", (0, 2.02 * scale, z))
    blender_asset(chest, "DispatchCoffer", (0, 0, z), scale=(scale, scale, scale))


def return_portal(parent, x, z):
    portal = model(parent, "ReturnBeacon")
    scale = 1.24
    blender_asset(portal, "TransitGate", (x, 0, z), scale=(scale, scale, scale))
    core = hidden_part(portal, "TransitPool", (x, 4.85 * scale, z))
    sign(
        portal,
        "ReturnPlaque",
        (x, 0.57 * scale, z - 2.04 * scale),
        (3.10 * scale, 0.64 * scale),
        "HOME",
        "315877",
        "F3F9EC",
    )
    for face in (-1, 1):
        ellipsoid(
            portal,
            f"TransitSpark{face}",
            (x, 4.85 * scale, z + face * 0.81 * scale),
            (0.35 * scale, 0.36 * scale, 0.16 * scale),
            "B8F6F4",
            "neon",
        )
    light = ET.SubElement(core, "Item", {"class": "PointLight"})
    props = ET.SubElement(light, "Properties")
    prop(props, "string", "Name", "TransitGlow")
    color = ET.SubElement(props, "Color3", name="Color")
    for component, value in zip("RGB", (0.32, 0.82, 1)):
        ET.SubElement(color, component).text = str(value)
    prop(props, "float", "Range", 12)
    prop(props, "float", "Brightness", 1.2)


_OVERRIDES_APPLIED = False


def _apply_zone_overrides():
    """Fold each late-zone module's court palette and arch layout into the shared tables once."""
    global _OVERRIDES_APPLIED
    if _OVERRIDES_APPLIED:
        return
    KITS.update(world_zones.overrides("COURT_KIT"))
    BLOCK_GATES.update(world_zones.overrides("GATE"))
    _OVERRIDES_APPLIED = True


def build_court(court, zone, next_width, reserved=False):
    _apply_zone_overrides()

    def hook(attr, default=None):
        return world_zones.hook(zone.name, attr, default)

    kit = KITS[zone.name]
    start = zone.start + zone.length
    reward_z = start + 0.55 * zone.court_length
    hook("pave_court", pave_court)(court, zone, kit, start)
    hook("court_rim", court_rim)(court, zone, kit, start)
    hook("cliff_silhouettes", cliff_silhouettes)(court, zone, kit, start)
    gate_z = start + zone.court_length
    gate = hook("forward_gate", forward_gate)(court, zone, kit, gate_z, next_width)
    if reserved:
        # The departure interaction is unrecorded. A translucent seal closes the
        # opening so the world ends at the arch, and the service can read the flag.
        attributes(gate, {"Reserved": True})
        layout = GATES.get(zone.name) or BLOCK_GATES[zone.name]
        soffit = layout.height - 8
        seal = part(gate, "ReservedSeal", (0, soffit / 2, gate_z), (layout.opening, soffit, 1.2), kit.light)
        prop(seal.find("Properties"), "float", "Transparency", 0.4)
        prop(seal.find("Properties"), "bool", "CastShadow", "false")
    mark = model(court, "GuardianMark")
    # A flush survey benchmark keeps the encounter anchor discoverable in Studio.
    disc(mark, "Datum", 0, 0.121, reward_z, 1.55, 0.025, kit.metal, "metal")
    reward_case(court, reward_z)
    return_portal(court, -11, reward_z)
    extra = hook("court_extra")
    if extra:
        extra(court, zone, kit, start)
