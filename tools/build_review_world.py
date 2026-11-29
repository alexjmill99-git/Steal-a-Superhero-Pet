"""Author the World 1 map as a static Roblox model, in studs with +Z outbound.

Run with Python 3.10+ from any directory. Use --check to test reproducibility.
The default Rojo project imports the result. Nothing in this file runs in-game.
"""

import argparse
import base64
import math
import struct
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODEL_FILE = ROOT / "world" / "WorldReview.rbxmx"
SKY_FILE = ROOT / "world" / "ExpeditionSky.rbxmx"

# Materials are serialized Roblox Enum.Material values. Most surfaces are matte.
MAT = {
    "plastic": 256,
    "smooth": 272,
    "neon": 288,
    "wood": 512,
    "slate": 800,
    "concrete": 816,
    "sandstone": 912,
    "metal": 1088,
    "grass": 1280,
    "sand": 1296,
    "snow": 1328,
}
NAVY, INK, BRASS = "243D4F", "172C3B", "D9AB58"
PARCHMENT, JADE, PALE = "EFDFC2", "438981", "A2DBD3"


def prop(properties, tag, name, value):
    ET.SubElement(properties, tag, name=name).text = str(value)


def model(parent, name):
    item = ET.SubElement(parent, "Item", {"class": "Model"})
    prop(ET.SubElement(item, "Properties"), "string", "Name", name)
    return item


def attributes(item, values):
    """Serialize instance attributes in Roblox's binary layout (string, bool, double)."""
    data = struct.pack("<I", len(values))
    for key in sorted(values):
        value = values[key]
        data += struct.pack("<I", len(key)) + key.encode()
        if isinstance(value, bool):
            data += b"\x03" + bytes((value,))
        elif isinstance(value, (int, float)):
            data += b"\x06" + struct.pack("<d", value)
        elif isinstance(value, str):
            data += b"\x02" + struct.pack("<I", len(value.encode())) + value.encode()
        else:
            raise TypeError(f"Unsupported attribute {key}: {value!r}")
    prop(item.find("Properties"), "BinaryString", "AttributesSerialize", base64.b64encode(data).decode())
    return item


def number(value):
    return format(round(value, 6) or 0, "g") if abs(value) < 1e-5 else f"{value:.6f}".rstrip("0").rstrip(".")


def part(
    parent,
    name,
    xyz,
    size,
    color,
    material="smooth",
    *,
    yaw=0,
    roll=0,
    pitch=0,
    collide=True,
    shape="block",
    kind="Part",
):
    if any(side <= 0 for side in size):
        raise ValueError(f"Invalid size for {name}: {size}")
    item = ET.SubElement(parent, "Item", {"class": kind})
    props = ET.SubElement(item, "Properties")
    prop(props, "string", "Name", name)
    prop(props, "bool", "Anchored", "true")
    prop(props, "bool", "CanCollide", str(collide).lower())
    prop(props, "bool", "CanTouch", "false")
    prop(props, "bool", "CanQuery", str(collide).lower())
    prop(props, "token", "Material", MAT[material])
    prop(props, "Color3uint8", "Color3uint8", int("FF" + color, 16))
    for face in ("TopSurface", "BottomSurface"):
        prop(props, "token", face, 0)
    if kind == "Part":
        prop(props, "token", "shape", {"block": 1, "ball": 0, "cylinder": 2}[shape])
    vector = ET.SubElement(props, "Vector3", name="size")
    frame = ET.SubElement(props, "CoordinateFrame", name="CFrame")
    for axis, point, length in zip("XYZ", xyz, size):
        ET.SubElement(vector, axis).text = number(length)
        ET.SubElement(frame, axis).text = number(point)
    # Matrix order Ry * Rx * Rz. A cylinder's longitudinal axis is local X.
    a, b, c = map(math.radians, (yaw, pitch, roll))
    ca, sa, cb, sb, cc, sc = math.cos(a), math.sin(a), math.cos(b), math.sin(b), math.cos(c), math.sin(c)
    rotation = (
        (ca * cc + sa * sb * sc, -ca * sc + sa * sb * cc, sa * cb),
        (cb * sc, cb * cc, -sb),
        (-sa * cc + ca * sb * sc, sa * sc + ca * sb * cc, ca * cb),
    )
    for row, values in enumerate(rotation):
        for col, value in enumerate(values):
            ET.SubElement(frame, f"R{row}{col}").text = number(value)
    return item


def plate(parent, name, x, z, width, depth, color, material="concrete", top=0, height=2):
    return part(parent, name, (x, top - height / 2, z), (width, height, depth), color, material)


def disc(parent, name, x, y, z, diameter, thickness, color, material="smooth"):
    return part(
        parent,
        name,
        (x, y, z),
        (thickness, diameter, diameter),
        color,
        material,
        roll=90,
        shape="cylinder",
        collide=False,
    )


@dataclass(frozen=True)
class Zone:
    name: str
    start: int
    length: int
    width: int
    court_width: int
    court_length: int
    pockets: tuple
    floor: str
    wall: str
    trim: str
    material: str
    title: str = ""
    fixture: bool = False


# Pocket (X, local Z) centers start at each field entrance. Every region begins
# where the previous court ends; the generator refuses a gap or an overlap.
ZONES = (
    Zone(
        "CalibrationYard",
        260,
        210,
        184,
        120,
        108,
        ((-27, 42), (31, 100), (-25, 166)),
        "AABC91",
        "9FAEA9",
        "D8AA59",
        "grass",
        "Calibration Yard",
    ),
    Zone(
        "RelayGrove",
        578,
        286,
        214,
        136,
        125,
        ((-34, 51), (42, 137), (-37, 222)),
        "86A981",
        "4A6B67",
        "64B5A1",
        "grass",
        "Relay Grove",
    ),
    # Fresh 34:33.5–34:48.5, with the player's trail speed at 80 studs/second.
    Zone(
        "SunwellBasin",
        989,
        408,
        224,
        144,
        208,
        ((38, 71), (-44, 200), (45, 330)),
        "E0BE88",
        "AB8461",
        "DA9658",
        "sand",
        "Sunwell Basin",
    ),
    Zone(
        "RimeArray",
        1605,
        416,
        236,
        156,
        216,
        ((-36, 74), (43, 211), (-37, 348)),
        "CCD9DE",
        "627A90",
        "8DCBD7",
        "snow",
        "Rime Array",
    ),
    # Zones 5–7 follow recorded biomes with our own greybox-plus kits. Their sizes
    # continue Rime's late-field pace (about 5 s per field at speed 80) and are proposals.
    Zone(
        "CinderWorks",
        2237,
        420,
        240,
        160,
        216,
        ((38, 75), (-42, 213), (40, 352)),
        "4B4748",
        "5E5350",
        "C4622F",
        "plastic",
        "Cinder Works",
    ),
    Zone(
        "ReclaimYard",
        2873,
        424,
        240,
        160,
        220,
        ((-40, 76), (44, 215), (-38, 355)),
        "687062",
        "7E837D",
        "5E9E3C",
        "plastic",
        "Reclamation Yard",
    ),
    Zone(
        "ConductorTerrace",
        3517,
        428,
        244,
        164,
        220,
        ((42, 77), (-40, 217), (44, 358)),
        "5A626F",
        "6F7888",
        "D7B159",
        "plastic",
        "Conductor Terrace",
    ),
    # Zones 8–10 are authored designs (owner decision 2026-11-28) built by tools/world_zones.
    Zone(
        "BulwarkSpan",
        4165,
        432,
        244,
        164,
        224,
        ((-42, 78), (40, 219), (-44, 361)),
        "756F67",
        "8C857C",
        "D9A441",
        "plastic",
        "Bulwark Span",
    ),
    Zone(
        "MeridianReach",
        4821,
        432,
        248,
        168,
        224,
        ((40, 78), (-44, 219), (42, 361)),
        "696C7B",
        "817F96",
        "8C7AD6",
        "plastic",
        "Meridian Reach",
    ),
    Zone(
        "SealSpire",
        5477,
        436,
        248,
        168,
        228,
        ((-40, 79), (42, 221), (-42, 364)),
        "5E5963",
        "776F7E",
        "BCA766",
        "plastic",
        "Seal Spire",
    ),
)
for _before, _after in zip(ZONES, ZONES[1:]):
    if _before.start + _before.length + _before.court_length != _after.start:
        raise ValueError(f"{_after.name} must start where {_before.name}'s court ends")


def authored_model():
    from world_courts import build_court
    from world_fields import build_field
    from world_figures import spawn_markers
    from world_hub import build_hub

    xml = ET.Element("roblox", version="4")
    world = model(xml, "WorldReview")
    build_hub(world)
    regions = model(world, "Regions")
    for i, zone in enumerate(ZONES):
        region = model(regions, zone.name)
        if zone.fixture:
            attributes(region, {"Fixture": True})
        field, court = model(region, "Field"), model(region, "Court")
        prop(court.find("Properties"), "token", "ModelStreamingMode", 1)
        prop(court.find("Properties"), "BinaryString", "Tags", "V29ybGRSZXZpZXdDb3VydA==")
        build_field(field, zone)
        last = i + 1 == len(ZONES)
        # The final court keeps its exit reserved until the departure interaction is recorded.
        build_court(court, zone, 48 if last else ZONES[i + 1].width, reserved=last)
        spawn_markers(field, zone)
    # Each instance on one physical line keeps generated diffs local to a part.
    result = ET.tostring(xml, encoding="unicode", short_empty_elements=True)
    return result.replace("><Item", ">\n<Item").replace("</roblox>", "\n</roblox>") + "\n"


def authored_sky():
    from world_art import texture_uri
    envelope = ET.Element("roblox", version="4")
    sky = ET.SubElement(envelope, "Item", {"class":"Sky"})
    props = ET.SubElement(sky, "Properties")
    prop(props, "string", "Name", "ExpeditionSky")
    prop(props, "bool", "CelestialBodiesShown", "false")
    prop(props, "int", "StarCount", 0)
    for face in ("Ft", "Bk", "Lf", "Rt", "Up", "Dn"):
        image = {"Up":"DaylightZenith", "Dn":"SkyNadir"}.get(face, "DaylightHorizon")
        ET.SubElement(ET.SubElement(props, "Content", name="Skybox"+face), "url").text = texture_uri(image)
    return ET.tostring(envelope, encoding="utf-8") + b"\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="check the committed model without writing")
    args = parser.parse_args()
    output = authored_model().encode("utf-8")
    for path, data in ((MODEL_FILE, output), (SKY_FILE, authored_sky())):
        if args.check:
            if not path.exists() or path.read_bytes().replace(b"\r\n", b"\n") != data:
                parser.exit(1, f"{path.name} differs from its source. Regenerate with this script.\n")
        else:
            path.parent.mkdir(exist_ok=True)
            path.write_bytes(data)
    print(f"{MODEL_FILE.name}: {output.count(b'<Item ')} instances")
