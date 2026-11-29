"""Small world-space forms shared by the World 1 scenery kits."""

import json
import math
from functools import cache
import xml.etree.ElementTree as ET

from build_review_world import ROOT, number, part, prop


@cache
def art_library():
    folder = ROOT / "world/art"
    catalog = json.loads((folder / "catalog.json").read_text(encoding="utf-8"))
    def optional(name):
        path = folder / name
        return json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
    cloud = optional("cloud-ids.json")
    readback = optional("mesh-ids.json").get("records", {})
    return catalog, cloud, readback


def texture_uri(name):
    images = art_library()[1].get("images", {})
    return "rbxassetid://" + images[name] if name in images else f"rbxasset://models/SuperheroPetsW1/{name}.png"


def blender_asset(parent, asset, origin, yaw=0, scale=(1, 1, 1), name=None, *, cast_shadow=True):
    """Place a painted mesh by its Blender ground pivot, retaining its asymmetric bounds."""
    catalog, cloud, readback = art_library()
    source = catalog[asset]
    native = readback.get(asset)
    if native and native["modelId"] != cloud.get("models", {}).get(asset):
        raise ValueError(f"{asset}: imported MeshId belongs to a different model revision")
    angle = math.radians(yaw)
    c, s = math.cos(angle), math.sin(angle)
    x, y, z = (a*b for a, b in zip(source["center"], scale, strict=True))
    center = (origin[0]+x*c+z*s, origin[1]+y, origin[2]-x*s+z*c)
    size = [a*b for a, b in zip(source["size"], scale, strict=True)]
    if native:
        uri = "rbxassetid://" + native["meshId"]
        # Open Cloud's FBX importer turns both horizontal mesh axes relative to
        # the authored Roblox coordinates. Verified by comparing imported vertex
        # positions with the Blender bake, including the counter and lodge fronts.
        rotation = [value * (-1 if i//3 in (0,2) else 1)
                    for i,value in enumerate(native["frame"][3:])]
        dimensions = [sum(abs(rotation[i*3+j])*size[i] for i in range(3)) for j in range(3)]
        raw_size = native.get("meshSize") or native.get("initialSize") or native["size"]
    else:
        uri = f"rbxasset://models/SuperheroPetsW1/{asset}.mesh"
        rotation = [1,0,0, 0,1,0, 0,0,1]
        dimensions, raw_size = size, source["size"]
    item = part(parent, name or asset, center, dimensions, "FFFFFF", yaw=yaw, collide=False, kind="MeshPart")
    props = item.find("Properties")
    frame = props.find("CoordinateFrame")
    for j in range(3):
        a, b, d = rotation[j], rotation[3+j], rotation[6+j]
        for i, value in enumerate((c*a+s*d, b, -s*a+c*d)):
            frame.find(f"R{i}{j}").text = number(value)
    initial = ET.SubElement(props, "Vector3", name="InitialSize")
    for axis, value in zip("XYZ", raw_size):
        ET.SubElement(initial, axis).text = number(value)
    for key, value in (("MeshId", uri), ("TextureID", texture_uri(source["atlas"]))):
        ET.SubElement(ET.SubElement(props, "Content", name=key), "url").text = value
    prop(props, "token", "RenderFidelity", 0)
    prop(props, "token", "CollisionFidelity", 2)
    if not cast_shadow:
        prop(props, "bool", "CastShadow", "false")
    return item


def stud(item, faces=("Top",)):
    """Expose the native toy-brick relief that Roblox draws on Plastic faces."""
    props = item.find("Properties")
    props.find("token[@name='Material']").text = "256"
    for face in faces:
        surface = props.find(f"token[@name='{face}Surface']")
        if surface is None:
            prop(props, "token", face + "Surface", 3)
        else:
            surface.text = "3"
    return item


def beam(parent, name, start, end, width, depth, color, material="smooth", collide=False):
    """Place a rectangular beam between two points, with local Y along its length."""
    dx, dy, dz = (b - a for a, b in zip(start, end))
    horizontal = math.hypot(dx, dz)
    center = tuple((a + b) / 2 for a, b in zip(start, end))
    return part(parent, name, center, (width, math.hypot(horizontal, dy), depth),
                color, material, pitch=math.degrees(math.atan2(horizontal, dy)),
                yaw=math.degrees(math.atan2(dx, dz)), collide=collide)


def wedge(parent, name, pos, size, color, material="smooth", yaw=0, roll=0, collide=False):
    return part(parent, name, pos, size, color, material, kind="WedgePart",
                yaw=yaw, roll=roll, collide=collide)


def ellipsoid(parent, name, pos, size, color, material="smooth", yaw=0, roll=0, collide=False):
    # A sphere SpecialMesh can stretch independently on all three axes.
    # A native Ball Part snaps to its smallest axis in some Studio edit paths.
    carrier = part(parent, name, pos, size, color, material, yaw=yaw, roll=roll, collide=collide)
    mesh = ET.SubElement(carrier, "Item", {"class": "SpecialMesh"})
    prop(ET.SubElement(mesh, "Properties"), "token", "MeshType", 3)
    return carrier


# Camera cutoffs in studs for world-space UI, by role. Starting values come from
# reference-analysis/build/phases/03-ui-work-orders.md#world-ui-distance-and-sizing;
# record tuned values in phases/13-world-ui-audit.md. Every placed BillboardGui and
# SurfaceGui gets an explicit, finite MaxDistance; none of them grows with distance.
WORLD_UI_CUTOFFS = {
    "PenGatePlate": 70,    # pen number read from the shared aisle
    "BayNumber": 70,       # lodge bay number
    "Assignment": 38,      # small assignment / upgrade plaque detail
    "LiftUpgrade": 38,     # training station upgrade plaque
    "Category": 85,        # leaderboard title
    "EmptyStandings": 48,  # leaderboard rows
    "Destination": 150,    # region gate title
    "ReturnPlaque": 80,    # home beacon sign
    "ShopName": 120,       # shop title billboard
    "InteractionRing": 55, # shop approach ring
    "OfferTitle": 120,     # pack showcase name and featured LIMITED! headline, read across the plaza
    "OfferArt": 150,       # giant wrapper and featured card faces; A 00:06 reads them from spawn
    "OfferCard": 110,      # sample cards fanned above a wrapper
    "OfferPrice": 90,      # Buy capsule on a display wedge; A 00:11 reads a price from spawn
}


def world_ui_cutoff(role):
    if role not in WORLD_UI_CUTOFFS:
        raise ValueError(f"{role}: world UI needs a named role with an explicit viewing cutoff")
    return WORLD_UI_CUTOFFS[role]


def sign(parent, name, pos, size, text, back_hex, text_hex, yaw=0, two_sided=False, max_distance=None):
    """A painted board with a fixed-density SurfaceGui per face and an explicit camera cutoff."""
    width, height = size
    cutoff = max_distance if max_distance is not None else world_ui_cutoff(name)
    if not 0 < cutoff < math.inf:
        raise ValueError(f"{name}: sign cutoff must be positive and finite")
    board = part(parent, name, pos, (width, height, 0.22), back_hex, yaw=yaw, collide=False)
    for face in ((5, 2) if two_sided else (5,)):
        surface = ET.SubElement(board, "Item", {"class": "SurfaceGui"})
        props = ET.SubElement(surface, "Properties")
        prop(props, "string", "Name", "SignFront" if face == 5 else "SignBack")
        prop(props, "token", "Face", face)
        prop(props, "token", "SizingMode", 1)
        prop(props, "float", "PixelsPerStud", 35)
        prop(props, "float", "MaxDistance", cutoff)
        prop(props, "float", "LightInfluence", 0.2)
        label = ET.SubElement(surface, "Item", {"class": "TextLabel"})
        props = ET.SubElement(label, "Properties")
        prop(props, "float", "BackgroundTransparency", 1)
        prop(props, "bool", "TextScaled", "true")
        prop(props, "token", "Font", 19)
        prop(props, "string", "Text", text)
        rgb = ET.SubElement(props, "Color3", name="TextColor3")
        for axis, offset in zip("RGB", (0, 2, 4)):
            ET.SubElement(rgb, axis).text = str(int(text_hex[offset:offset + 2], 16) / 255)
        for key, xs, ys in (("Size", 0.92, 0.83), ("Position", 0.04, 0.085)):
            vector = ET.SubElement(props, "UDim2", name=key)
            for axis, value in (("XS", xs), ("XO", 0), ("YS", ys), ("YO", 0)):
                ET.SubElement(vector, axis).text = str(value)
    return board
