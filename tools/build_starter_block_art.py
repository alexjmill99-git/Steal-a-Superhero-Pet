"""Rebuild legacy starter BlockArt on hidden carriers.

Coordinates are ground-relative Roblox studs with -Z forward. The existing
MeshPart and bones remain the stable pivot and animation hierarchy.
"""
from math import atan2, cos, degrees, dist, radians, sin
from pathlib import Path
import json
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1] / "world/art"
FACE_RECEIPTS = ROOT / "Starters/faces/receipts.json"


class Art:
    def __init__(self, folder, pivot, scale, face_id):
        self.folder = folder
        self.pivot = pivot
        self.scale = scale
        self.face_id = face_id
        self.groups = {}
        self.count = 0

    def block(self, joint, name, pos, size, color, yaw=0, roll=0, pitch=0):
        if joint not in self.groups:
            group = ET.SubElement(self.folder, "Item", {"class": "Folder", "referent": f"ART{joint}"})
            ET.SubElement(ET.SubElement(group, "Properties"), "string", name="Name").text = joint
            self.groups[joint] = group
        self.count += 1
        part = ET.SubElement(self.groups[joint], "Item", {"class": "Part", "referent": f"ART{self.count}"})
        props = ET.SubElement(part, "Properties")
        ET.SubElement(props, "string", name="Name").text = name
        ET.SubElement(props, "Color3uint8", name="Color3uint8").text = str(int("ff" + color, 16))
        ET.SubElement(props, "token", name="shape").text = "1"
        for face in ("TopSurface", "BottomSurface"):
            ET.SubElement(props, "token", name=face).text = "0"
        for prop, value in (
            ("Anchored", True), ("CanCollide", False), ("CanQuery", False), ("CanTouch", False),
        ):
            ET.SubElement(props, "bool", name=prop).text = str(value).lower()
        extent = ET.SubElement(props, "Vector3", name="size")
        frame = ET.SubElement(props, "CoordinateFrame", name="CFrame")
        origin, axes = self.pivot
        center = tuple(offset + dot(row, pos)*self.scale for offset, row in zip(origin, axes))
        for axis, width, position in zip("XYZ", size, center):
            ET.SubElement(extent, axis).text = f"{width*self.scale:.6f}"
            ET.SubElement(frame, axis).text = f"{position:.6f}"
        a, b, c = map(radians, (yaw, roll, pitch))
        # R_y(yaw) R_z(roll) R_x(pitch).
        matrix = (
            (cos(a)*cos(b), -cos(a)*sin(b)*cos(c)+sin(a)*sin(c), cos(a)*sin(b)*sin(c)+sin(a)*cos(c)),
            (sin(b), cos(b)*cos(c), -cos(b)*sin(c)),
            (-sin(a)*cos(b), sin(a)*sin(b)*cos(c)+cos(a)*sin(c), -sin(a)*sin(b)*sin(c)+cos(a)*cos(c)),
        )
        for row, axis in enumerate(axes):
            for column, values in enumerate(zip(*matrix)):
                ET.SubElement(frame, f"R{row}{column}").text = f"{dot(axis, values):.8f}"
        return part

    def stud_rows(self, joint, xs, y, zs, color, width=0.16):
        for x in xs:
            for z in zs:
                self.block(joint, "Square stud", (x, y, z), (width, 0.072, width), color)

    def beam(self, joint, name, start, end, width, depth, color, overlap=0):
        dx, dy, dz = (b - a for a, b in zip(start, end))
        center = tuple((a + b) / 2 for a, b in zip(start, end))
        horizontal = (dx*dx + dz*dz)**0.5
        self.block(
            joint, name, center, (width, dist(start, end)+overlap, depth), color,
            yaw=degrees(atan2(dx, dz)), pitch=degrees(atan2(horizontal, dy)),
        )

    def face(self, part):
        decal = ET.SubElement(part, "Item", {"class": "Decal", "referent": "ARTFace"})
        props = ET.SubElement(decal, "Properties")
        ET.SubElement(props, "string", name="Name").text = "FacePainting"
        ET.SubElement(props, "token", name="Face").text = "5"
        ET.SubElement(ET.SubElement(props, "Content", name="Texture"), "url").text = f"rbxassetid://{self.face_id}"


def echowing(a):
    dark, ink, slate = "111a35", "23355e", "344d7e"
    pine, mint, brass, cream = "087489", "56c5c9", "e8af4f", "fae9c7"
    pale_teal, blue_muzzle = "95d9db", "637eaa"
    a.block("Body", "Chest", (0, 1.00, 0.15), (0.94, 0.80, 0.78), ink)
    a.block("Body", "Chest bib", (0, 0.93, -0.245), (0.64, 0.45, 0.13), slate)
    a.block("Body", "Badge frame", (0, 0.94, -0.32), (0.24, 0.23, 0.045), brass)
    for i, height in enumerate((0.072, 0.143, 0.10)):
        a.block("Body", "Echo badge", ((i-1)*0.06, 0.94, -0.351), (0.04, height, 0.02), dark)
    a.face(a.block("Head", "Box cowl", (0, 1.47, -0.09), (1.22, 0.75, 0.86), dark))
    a.block("Head", "Brow", (0, 1.77, -0.475), (1.17, 0.16, 0.16), slate)
    a.block("Head", "Muzzle", (0, 1.26, -0.505), (0.53, 0.21, 0.28), blue_muzzle)
    a.block("Head", "Nose", (0, 1.34, -0.666), (0.16, 0.103, 0.07), dark)
    a.block("Head", "Mouth", (0, 1.225, -0.652), (0.23, 0.041, 0.035), "733b4a")
    a.stud_rows("Head", (-0.16, 0.16), 1.871, (-0.12, 0.16), "465777", 0.15)
    for side, x in (("L", -1), ("R", 1)):
        ear, wing, wrist = "Ear"+side, "Wing"+side, "Wrist"+side
        a.block("Head", "Fang", (x*0.194, 1.122, -0.632), (0.079, 0.13, 0.09), cream)
        a.block("Head", "Cheek armor", (x*0.55, 1.28, -0.40), (0.14, 0.17, 0.25), slate)
        for y in (1.44, 1.62):
            for z in (-0.22, -0.01, 0.20):
                a.block("Head", "Cowl stud", (x*0.630, y, z), (0.067, 0.139, 0.139), "344461")
        a.block(ear, "Ear base", (x*0.365, 1.96, -0.055), (0.37, 0.36, 0.30), ink)
        a.block(ear, "Ear step", (x*0.44, 2.20, -0.066), (0.24, 0.24, 0.24), slate)
        a.block(ear, "Ear tip", (x*0.49, 2.35, -0.07), (0.14, 0.16, 0.18), slate)
        a.block(ear, "Ear lining", (x*0.39, 2.02, -0.215), (0.15, 0.31, 0.055), pine)
        for index, width in enumerate((0.22, 0.16, 0.10)):
            a.block(ear, "Receiver fold", (x*(0.39+0.035*index), 1.98+0.115*index, -0.248),
                    (width, 0.053, 0.045), pale_teal, roll=x*12)
        a.block(wing, "Scapula", (x*0.44, 1.33, 0.36), (0.32, 0.27, 0.34), slate, roll=x*22)
        a.beam(wrist, "Wrist thumb", (x*1.03, 1.56, -0.11), (x*1.11, 1.75, -0.26), 0.12, 0.12, brass)
        a.block(wrist, "Thumb claw", (x*1.13, 1.76, -0.31), (0.10, 0.10, 0.18), cream)
        # The staggered finger tips make three separate scallops on the trailing edge.
        for span, height, aft in ((1.20, 1.53, 0.96), (1.59, 1.63, 0.72), (1.96, 1.73, 0.42)):
            a.beam(wrist, "Wing finger", (x*1.03, 1.60, -0.06), (x*span, height, aft),
                   0.079, 0.085, slate)
            a.block(wrist, "Web lobe", (x*span, height-0.05, aft-0.15), (0.19, 0.094, 0.34), pine)
            a.block(wrist, "Finger tip", (x*span, height, aft), (0.085, 0.086, 0.12), mint)
        a.block("Body", "Hind foot", (x*0.29, 0.41, 0.30), (0.27, 0.35, 0.37), dark)
        for toe in (-0.06, 0.06):
            a.block("Body", "Toe", (x*0.29+toe, 0.28, 0.093), (0.062, 0.10, 0.09), cream)
        a.block(wing, "Wing shoulder", (x*0.46, 1.30, -0.025), (0.44, 0.24, 0.31), ink)
        a.block(wing, "Proximal spar", (x*0.70, 1.45, -0.104), (0.66, 0.18, 0.18), dark, roll=x*21)
        a.block(wing, "Inner membrane", (x*0.70, 1.35, 0.22), (0.62, 0.12, 0.65), pine, roll=x*14)
        a.block(wing, "Inner trailing step", (x*0.65, 1.30, 0.58), (0.50, 0.11, 0.24), pine, roll=x*14)
        a.block(wrist, "Wrist cuff", (x*0.98, 1.54, -0.09), (0.23, 0.22, 0.24), brass)
        for column, (height, depth) in enumerate(((1.55, 0.76), (1.61, 0.60), (1.67, 0.42), (1.73, 0.24))):
            cx = x*(1.13 + 0.24*column)
            a.block(wrist, "Membrane step", (cx, height, depth/2-0.04), (0.29, 0.105, depth), pine)
            a.block(wrist, "Outer spar", (cx, height+0.046, -0.095), (0.29, 0.13, 0.17), brass)
            a.block(wrist, "Wing trailing rib", (cx, height+0.057, 0.12), (0.075, 0.042, 0.34-column*0.065), pale_teal)
        a.block(wrist, "Wingtip", (x*2.015, 1.77, -0.10), (0.21, 0.10, 0.15), slate)
        for u in (0.61, 0.80):
            for z in (0.10, 0.30):
                a.block(wing, "Square stud", (x*u, 1.439+(u-0.70)*0.25, z),
                        (0.15, 0.080, 0.15), "48a9a4", roll=x*14)


def springback(a):
    hide, face, armor, gold = "763727", "edbe90", "df6032", "ffad58"
    dark, ivory, claw_color = "302020", "ffdfae", "6e382d"
    a.block("Body", "Belly", (0, 0.89, 0.02), (1.44, 0.74, 1.79), face)
    a.block("Body", "Bib", (0, 0.86, -0.77), (0.83, 0.61, 0.30), face)
    for index, (width, z) in enumerate(((1.62, -0.65), (1.88, -0.25), (1.96, 0.16), (1.77, 0.57), (1.39, 0.95))):
        height = (1.44, 1.61, 1.68, 1.60, 1.40)[index]
        a.block("Body", "Dorsal scute", (0, height, z), (width-0.42, 0.31, 0.44), armor)
        # Three overlapping bevels make a raised herringbone down the back.
        a.block("Body", "Keel scale", (0, height+0.18, z+0.04), (0.28, 0.14, 0.45), gold, pitch=-13)
        a.stud_rows("Body", (-0.30, 0, 0.30), height+0.239, (z,), "ffc176", 0.16)
        for x in (-1, 1):
            a.block("Body", "Dorsal scale", (x*(width*0.17), height+0.155, z+0.055),
                    (width*0.26, 0.125, 0.48), "f5783c", yaw=x*23, pitch=-11)
            a.block("Body", "Lower flank scale", (x*(width/2-0.085), height-0.39, z+0.14),
                    (0.17, 0.30, 0.42), "ab4627", yaw=x*10, roll=x*19)
            a.block("Body", "Flank scute", (x*(width/2-0.25), height-0.24, z+0.05), (0.42, 0.59, 0.44), armor, roll=x*17)
            a.block("Body", "Scute pin", (x*(width/2-0.022), height-0.18, z+0.08),
                    (0.082, 0.16, 0.16), gold)
    a.block("Head", "Crown", (0, 1.39, -1.06), (1.20, 0.74, 0.77), hide)
    a.block("Head", "Brow plate", (0, 1.68, -1.34), (0.99, 0.23, 0.35), armor)
    a.face(a.block("Head", "Face", (0, 1.34, -1.425), (1.05, 0.57, 0.22), face))
    a.block("Head", "Snout bridge", (0, 1.23, -1.60), (0.48, 0.33, 0.38), face)
    a.block("Head", "Snout step", (0, 1.14, -1.80), (0.32, 0.18, 0.20), ivory)
    a.block("Head", "Nose", (0, 1.19, -1.92), (0.19, 0.088, 0.09), dark)
    a.block("Head", "Mouth seam", (0, 1.078, -1.909), (0.16, 0.032, 0.04), hide)
    for side, x in (("L", 1), ("R", -1)):
        a.block("Head", "Ear", (x*0.58, 1.61, -0.99), (0.26, 0.33, 0.25), hide, roll=-x*18)
        a.block("Head", "Ear inset", (x*0.61, 1.64, -1.128), (0.13, 0.18, 0.04), face, roll=-x*18)
        a.block("Head", "Temple scale", (x*0.55, 1.57, -1.25), (0.22, 0.20, 0.33), gold, yaw=x*23)
        for leg, z in (("Front", -0.65), ("Hind", 0.70)):
            joint = leg+side
            a.block(joint, "Leg", (x*0.67, 0.58, z), (0.44, 0.80, 0.46), hide)
            a.block(joint, "Paw", (x*0.67, 0.18, z-0.11), (0.53, 0.35, 0.57), ivory)
            for claw in (-0.16, 0, 0.16):
                a.block(joint, "Digging claw", (x*0.67+claw, 0.10, z-0.424), (0.105, 0.15, 0.15), claw_color)
    # The loop follows the retained tail-chain pivots, with a seam deliberately
    # centered on each hinge and a gold cap under CastOrigin.
    points = (
        (0, 0.94, 0.86), (0.46, 0.76, 1.01), (0.79, 1.08, 1.29),
        (0.72, 1.61, 1.53), (0.28, 1.98, 1.75), (-0.24, 2.23, 1.69),
        (-0.615, 2.028, 1.431), (-0.66, 1.60, 1.54), (-0.50, 1.24, 1.77),
        (-0.12, 1.18, 1.95), (0.29, 1.36, 1.98), (0.537, 1.943, 1.525),
        (0.50, 1.67, 1.75), (0.36, 1.31, 1.83), (0.11, 1.071, 1.62),
    )
    for index, (start, end) in enumerate(zip(points, points[1:])):
        joint = "TailBase" if index < 6 else "TailArc" if index < 11 else "TailTip"
        a.beam(joint, "Spring segment", start, end, 0.34, 0.34, hide, 0.21)
        middle = tuple((b+c)/2 for b, c in zip(start, end))
        a.block(joint, "Copper spring link", middle, (0.36, 0.24, 0.37), armor)
        a.block(joint, "Raised tail fastener", (middle[0], middle[1], middle[2]+0.205), (0.145, 0.145, 0.052), gold)
    a.block("TailTip", "Spring cap", points[-1], (0.40, 0.35, 0.39), gold)


def prismhorn(a):
    wool, shade, cuff, ash = "62277f", "391941", "87449d", "e4c49f"
    dark, white, ice = "271b30", "ffe8c2", "b8eaf0"
    horn_gold, horn_shadow, horn_rim = "edac29", "b8780f", "ffd270"
    a.block("Body", "Fleece core", (0, 1.14, 0.23), (1.80, 1.14, 1.94), wool)
    a.block("Body", "Fleece saddle", (0, 1.70, 0.25), (1.68, 0.24, 1.53), cuff)
    a.block("Body", "Brisket", (0, 1.10, -0.75), (1.12, 0.65, 0.25), ash)
    a.stud_rows("Body", (-0.58, -0.29, 0, 0.29, 0.58), 1.846, (-0.29, 0.05, 0.39, 0.73), "a75cba", 0.17)
    a.block("Body", "Ram tail", (0, 1.34, 1.30), (0.48, 0.35, 0.42), shade)
    a.block("Body", "Tail tip", (0, 1.46, 1.53), (0.34, 0.25, 0.19), white)
    a.block("Head", "Ram face", (0, 1.94, -0.66), (1.21, 0.94, 0.89), shade)
    a.block("Head", "Forehead fleece", (0, 2.32, -0.79), (1.10, 0.29, 0.64), cuff)
    a.face(a.block("Head", "Face mask", (0, 1.97, -1.115), (1.03, 0.62, 0.20), wool))
    a.block("Head", "Muzzle", (0, 1.64, -1.22), (0.71, 0.26, 0.31), white)
    a.block("Head", "Split nose", (0, 1.72, -1.39), (0.20, 0.10, 0.046), dark)
    a.block("Head", "Mouth", (0, 1.592, -1.386), (0.26, 0.031, 0.028), shade)
    a.stud_rows("Head", (-0.23, 0, 0.23), 2.487, (-0.97,), white, 0.149)
    for side, x in (("L", 1), ("R", -1)):
        for z in (-0.43, -0.05, 0.34, 0.72, 1.03):
            y = 1.45 if z < 0.9 else 1.32
            a.block("Body", "Fleece lock", (x*0.87, y, z), (0.29, 0.41, 0.33), cuff)
            a.block("Body", "Fleece shadow", (x*0.88, y-0.36, z+0.06), (0.24, 0.35, 0.30), shade)
        for i, (span, height) in enumerate(((0.28, 1.21), (0.50, 1.46), (0.67, 1.65))):
            a.block("Body", "Ruff lock", (x*span, height, -0.77+0.07*i), (0.32, 0.51, 0.36),
                    ash if i < 2 else cuff, roll=-x*17)
            a.block("Body", "Ruff curl", (x*(span+0.03), height+0.13, -0.94+0.07*i),
                    (0.23, 0.19, 0.14), white, roll=-x*17)
        for leg, z in (("Front", -0.65), ("Hind", 0.70)):
            joint = leg+side
            a.block(joint, "Leg", (x*0.66, 0.63, z), (0.39, 0.80, 0.40), wool)
            a.block(joint, "Fetlock", (x*0.66, 0.38, z), (0.44, 0.27, 0.44), cuff)
            for toe in (-0.108, 0.108):
                a.block(joint, "Cloven hoof", (x*0.66+toe, 0.136, z-0.064), (0.19, 0.27, 0.46), white)
        a.block("Head", "Side ear", (x*0.67, 2.07, -0.50), (0.44, 0.21, 0.29), ash, roll=x*22)
        a.block("Head", "Ear inset", (x*0.76, 2.10, -0.655), (0.18, 0.105, 0.042), cuff, roll=x*22)
        for y in (1.70, 1.87):
            for z in (-0.94, -0.72):
                a.block("Head", "Cheek stud", (x*0.624, y, z), (0.065, 0.132, 0.132), cuff)
        horn = [(x*u, y, z) for u, y, z in (
            (0.54, 2.37, -0.49), (0.82, 2.43, -0.13), (1.10, 2.15, -0.14),
            (1.12, 1.92, -0.48), (0.99, 2.05, -0.80), (0.84, 2.37, -1.02),
            (0.72, 2.68, -1.12), (0.50, 3.08, -1.15),
        )]
        for index, (start, end) in enumerate(zip(horn, horn[1:])):
            width = 0.31-index*0.022
            a.beam("Head", "Prism horn step", start, end, width, width, horn_shadow if index < 2 else horn_gold, 0.14)
            # Raised transverse ridges turn with the curved horn.
            first = tuple(v+(w-v)*0.48 for v, w in zip(start, end))
            last = tuple(v+(w-v)*0.66 for v, w in zip(start, end))
            a.beam("Head", "Horn growth ring", first, last, width+0.072, width+0.072,
                   ice if index in (2, 4, 6) else horn_rim)
        a.beam("Head", "Split horn prong", horn[5], (x*0.96, 2.76, -0.72), 0.15, 0.15, horn_rim, 0.08)
        a.block("Head", "Horn seat", (x*0.57, 2.35, -0.49), (0.37, 0.34, 0.33), shade)


def dot(a, b):
    return sum(x*y for x, y in zip(a, b))


def frame(props, key):
    data = props.find(f"./CoordinateFrame[@name='{key}']")
    return tuple(float(data.findtext(axis)) for axis in "XYZ"), tuple(
        tuple(float(data.findtext(f"R{i}{j}")) for j in range(3)) for i in range(3)
    )


def combine(parent, child):
    origin, axes = parent
    offset, rotation = child
    return (
        tuple(x + dot(row, offset) for x, row in zip(origin, axes)),
        tuple(tuple(dot(row, column) for column in zip(*rotation)) for row in axes),
    )


def scale_carrier(props, mesh, scale, reference_height):
    size = props.find("./Vector3[@name='size']")
    ratio = reference_height*scale/float(size.findtext("Y"))
    # The carrier still points to its original hidden mesh. Scale its dimensions
    # and hierarchy in place, including cast sockets. Leave InitialSize native.
    frames = [
        props.find("./CoordinateFrame[@name='CFrame']"),
        props.find("./CoordinateFrame[@name='PivotOffset']"),
        *mesh.iterfind(".//Item[@class='Bone']/Properties/CoordinateFrame[@name='CFrame']"),
    ]
    if abs(ratio - 1) > 1e-10:
        for body in (size, *frames):
            for axis in "XYZ":
                component = body.find(axis)
                component.text = str(float(component.text)*ratio)


def rebuild(path, design, scale, reference_height, face_id):
    tree = ET.parse(path)
    model = tree.find("./Item")
    mesh = model.find("./Item[@class='MeshPart']")
    props = mesh.find("Properties")
    if mesh.find("./Item[@class='SurfaceAppearance']") is not None and float(props.findtext("float[@name='Transparency']", "0")) < 1:
        print(f"Keeping textured production skin in {path.name}")
        return
    scale_carrier(props, mesh, scale, reference_height)
    for old in model.findall("./Item[@class='Folder']"):
        if old.findtext("./Properties/string[@name='Name']") == "BlockArt":
            model.remove(old)
    for name, field_type, value in (("Transparency", "float", "1"), ("CastShadow", "bool", "false")):
        field = props.find(f"./*[@name='{name}']")
        if field is None:
            field = ET.SubElement(props, field_type, name=name)
        field.text = value
    folder = ET.SubElement(model, "Item", {"class": "Folder", "referent": "ART"})
    ET.SubElement(ET.SubElement(folder, "Properties"), "string", name="Name").text = "BlockArt"
    art = Art(folder, combine(frame(props, "CFrame"), frame(props, "PivotOffset")), scale, face_id)
    design(art)
    bones = {bone.findtext("./Properties/string[@name='Name']") for bone in mesh.iterfind(".//Item[@class='Bone']")}
    assert art.groups.keys() <= bones, art.groups.keys() - bones
    ET.indent(tree, space="  ")
    with path.open("wb") as output:
        tree.write(output, encoding="utf-8")
        output.write(b"\n")
    print(f"{path.stem}: {art.count} native parts across {len(art.groups)} joints")


if __name__ == "__main__":
    faces = json.loads(FACE_RECEIPTS.read_text(encoding="utf-8"))
    for key in ("assetId", "hash"):
        values = [face[key] for face in faces.values()]
        if len(set(values)) != len(values):
            raise ValueError(f"Each species needs unique painted face artwork ({key})")
    for name, path, design, scale, reference_height in (
        ("Echowing", "Echowing/EchowingRig.rbxmx", echowing, 1.36, 2.385420322418213),
        ("Springback", "Starters/SpringbackRig.rbxmx", springback, 1.70, 2.4151923656463623),
        ("Prismhorn", "Starters/PrismhornRig.rbxmx", prismhorn, 2.85, 3.1708545684814453),
    ):
        rebuild(ROOT / path, design, scale, reference_height, faces[name+"Face"]["assetId"])
