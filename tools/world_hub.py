"""World 1 headquarters. Distances and elevations are in Roblox studs."""

import base64
import math
import xml.etree.ElementTree as ET
from itertools import pairwise

from build_review_world import model, number, part, plate, prop
from world_art import blender_asset, sign, stud, world_ui_cutoff

INK = "283444"
SLATE = "727D91"
STONE = "B9BBC4"
FLOOR = "D5C9B3"
CREAM = "FFF6DD"
TURF = "96E83F"
TEAL = "10898B"
SWATCHES = (
    "F3F1E9",
    "EB5157",
    "EE8934",
    "EDC735",
    "9BD447",
    "A1ACB6",
    "EC82A8",
    "B76CBD",
    "4EB266",
    "18B8AA",
    "394251",
    "8156BD",
    "497CCB",
    "51ACDF",
    "956448",
)
PLOT_COLORS = tuple(SWATCHES[i] for i in (9, 1, 12, 3, 11, 8))
HUB_SCALE = 0.75
YARD_ENTRANCE_Z = 260
HUB_WIDTH = 300 * HUB_SCALE
HUB_DEPTH = 260 * HUB_SCALE
START_Z = YARD_ENTRANCE_Z - HUB_DEPTH
ROW_CENTERS = tuple(START_Z + 24 + row * 56 for row in range(3))
GATE_X = 52 * HUB_SCALE
PLOT_WIDTH = 60 * HUB_SCALE
PLOT_DEPTH = 88 * HUB_SCALE
MARKET_APPROACH_Z = YARD_ENTRANCE_Z - 26


class Frame:
    """Place art and collision in a group facing local -Z."""

    def __init__(self, parent, name, origin, yaw=0, scale=1, *, horizontal=1):
        self.obj = model(parent, name)
        self.origin = origin
        self.yaw = yaw
        self.scale = scale
        self.horizontal = horizontal
        self.sine = math.sin(math.radians(yaw))
        self.cosine = math.cos(math.radians(yaw))

    def point(self, x, y, z):
        ox, oy, oz = self.origin
        return (
            ox + self.scale * self.horizontal * (self.cosine * x + self.sine * z),
            oy + self.scale * y,
            oz + self.scale * self.horizontal * (-self.sine * x + self.cosine * z),
        )

    def child(self, name, x, y, z, *, yaw=0, scale=1):
        return Frame(self.obj, name, self.point(x, y, z), self.yaw + yaw, self.scale * scale, horizontal=self.horizontal)

    def dimensions(self, size):
        x, y, z = size
        return (self.scale * self.horizontal * x, self.scale * y, self.scale * self.horizontal * z)

    def asset(self, kind, pos=(0, 0, 0), *, yaw=0, scale=(1, 1, 1), name=None):
        return blender_asset(
            self.obj, kind, self.point(*pos), self.yaw + yaw, self.dimensions(scale), name=name
        )

    def solid(self, name, pos, size, color, material="smooth", *, collide=True):
        return part(
            self.obj,
            name,
            self.point(*pos),
            self.dimensions(size),
            color,
            material,
            yaw=self.yaw,
            collide=collide,
        )

    def hull(self, name, pos, size):
        collider = self.solid(name, pos, size, INK)
        prop(collider.find("Properties"), "float", "Transparency", 1)
        return collider

    def tablet(self, name, pos, size, words, back, ink, *, two_sided=False):
        return sign(
            self.obj,
            name,
            self.point(*pos),
            (self.scale * self.horizontal * size[0], self.scale * size[1]),
            words,
            back,
            ink,
            yaw=self.yaw,
            two_sided=two_sided,
        )


def shelter(lot, number):
    house = lot.child("RestLodge", 0, 0.32, 71 * HUB_SCALE, scale=1.27)
    house.asset("ResidentLodge")
    roof = house.asset("LodgeRoof")
    roof.find("Properties/Color3uint8").text = str(int("FF" + SLATE, 16))
    house.asset("ShelterBadge", (0, 6.02, -4.43), scale=(1.15, 1.15, 1.15))
    house.tablet("BayNumber", (0, 4.65, 2.82), (7.5, 2), f"PEN  {number:02d}", INK, CREAM)
    house.hull("SleepingShelf", (0, 0.45, 0.62), (14.32, 0.90, 6.70))
    house.hull("RearPanel", (0, 3.55, 3.52), (13.50, 5.50, 0.70))
    for side in (-1, 1):
        house.hull(f"Column{side}", (side * 6.24, 3.74, -2.10), (0.84, 6.16, 0.87))
    # The Blender-to-Roblox forward conversion reflects the authored X coordinate.
    house.hull("TroughHull", (-9.25, 0.68, -5.5), (3.46, 1.36, 6.12))


def lift_panel(case):
    """Mount one GUI on the case so the panel and its controls share a face."""
    def item(parent, kind, name):
        node = ET.SubElement(parent, "Item", {"class": kind})
        props = ET.SubElement(node, "Properties")
        prop(props, "string", "Name", name)
        return node, props

    def color(props, name, hex_rgb):
        rgb = ET.SubElement(props, "Color3", name=name)
        for channel, start in zip("RGB", (0, 2, 4)):
            ET.SubElement(rgb, channel).text = number(int(hex_rgb[start:start + 2], 16) / 255)

    def box(props, position, size):
        for key, (x, y) in (("Position", position), ("Size", size)):
            dim = ET.SubElement(props, "UDim2", name=key)
            for axis, value in (("XS", x), ("XO", 0), ("YS", y), ("YO", 0)):
                ET.SubElement(dim, axis).text = number(value)
        prop(props, "int", "BorderSizePixel", 0)

    def corners(parent, scale):
        _, props = item(parent, "UICorner", "Corners")
        dim = ET.SubElement(props, "UDim", name="CornerRadius")
        ET.SubElement(dim, "S").text = number(scale)
        ET.SubElement(dim, "O").text = "0"

    def label(kind, name, words, position, size, ink=CREAM, back=None, font=19):
        node, props = item(panel, kind, name)
        box(props, position, size)
        prop(props, "string", "Text", words)
        prop(props, "token", "Font", font)
        prop(props, "bool", "TextScaled", "true")
        color(props, "TextColor3", ink)
        if back:
            color(props, "BackgroundColor3", back)
            corners(node, 0.19)
            _, padding = item(node, "UIPadding", "Padding")
            for edge in ("Top", "Bottom", "Left", "Right"):
                dim = ET.SubElement(padding, "UDim", name="Padding" + edge)
                ET.SubElement(dim, "S").text = "0.10"
                ET.SubElement(dim, "O").text = "0"
        else:
            prop(props, "float", "BackgroundTransparency", 1)

    surface, props = item(case, "SurfaceGui", "LiftUpgrade")
    prop(props, "token", "Face", 5)  # Front
    prop(props, "token", "SizingMode", 1)  # PixelsPerStud
    prop(props, "float", "PixelsPerStud", 60)
    prop(props, "float", "MaxDistance", world_ui_cutoff("LiftUpgrade"))
    prop(props, "float", "LightInfluence", 0.12)
    prop(props, "bool", "Active", "true")
    panel, props = item(surface, "Frame", "Panel")
    box(props, (0.055, 0.10), (0.89, 0.82))
    color(props, "BackgroundColor3", "213A4E")
    corners(panel, 0.075)
    _, props = item(panel, "UIStroke", "Rim")
    prop(props, "float", "Thickness", 2)
    color(props, "Color", "456778")

    label("TextLabel", "Title", "Lift Upgrade", (0.05, 0.065), (0.90, 0.26))
    label("TextLabel", "Level", "Level 1 → 2", (0.05, 0.35), (0.90, 0.20), ink="ABE8C6", font=18)
    label("TextButton", "Cash", "$250", (0.075, 0.64), (0.50, 0.26), back="9E3F4B")
    label("TextLabel", "Robux", "R$ 1", (0.61, 0.64), (0.315, 0.26), back="744F98")


def deadlift_station(lot, side):
    trainer = lot.child("TrainingPoint", side * 10.9 * HUB_SCALE, 0, -8.3)
    trainer.asset("DeadliftPlatform")
    trainer.hull("TrainingDeckHull", (0, 0.1265, 0), (9.7, 0.253, 6))
    # Fresh 01:01. The face is roughly half a mat wide and reads from the aisle.
    board = trainer.child("UpgradeStand", side * 8.35, 0, 0.35, scale=1.08)
    board.solid("Foot", (0, 0.16, 0), (3.2, 0.32, 1.8), INK)
    board.solid("Neck", (0, 0.89, 0), (0.92, 1.16, 0.61), SLATE)
    case = board.solid("Case", (0, 3.16, 0), (5.65, 3.82, 0.54), "15283B")
    board.solid("Crown", (0, 5.01, 0), (5.65, 0.16, 0.58), "63DAD1")
    lift_panel(case)
    # Extra iron fits the exposed sleeves of the selected Blender bar.
    for tier, x, diameter, color in ((2, 3.96, 1.72, "566E73"), (3, 4.14, 1.48, "88B5AD")):
        for hand in (-1, 1):
            weight = part(board.obj, f"Tier{tier}Plate{hand}", trainer.point(hand * x, 1.362, -0.13),
                          (0.16, diameter, diameter), color, "metal", yaw=trainer.yaw,
                          shape="cylinder", collide=False)
            prop(weight.find("Properties"), "float", "Transparency", 1)
    review_fixture(board)


def review_fixture(frame):
    props = frame.obj.find("Properties")
    prop(props, "token", "ModelStreamingMode", 1)  # Atomic, including its sign faces.
    prop(props, "BinaryString", "Tags", base64.b64encode(b"WorldReviewPlotFixture").decode("ascii"))


def pen_management(lot):
    # A 07:08. A low bulk-placement pedestal sits beside the rear landmark.
    desk = lot.child("PenDispatch", 6.8 * HUB_SCALE, 0.32, 61.5 * HUB_SCALE)
    desk.solid("Plinth", (0, 0.15, 0), (4.4, 0.30, 3.1), INK)
    desk.solid("Case", (0, 1.32, 0), (3.92, 2.06, 2.71), "667582")
    desk.solid("Lip", (0, 2.42, 0), (4.32, 0.21, 3.02), INK)
    desk.tablet("Assignment", (0, 1.38, -1.37), (3.68, 1.37), "Assign best pets", INK, CREAM)
    desk.solid("Key", (0, 2.62, 0), (3.62, 0.21, 2.32), TEAL)
    for i, (x, z, diameter) in enumerate(((0, -0.33, 0.93), (-0.66, 0.18, 0.47),
                                          (0, 0.50, 0.49), (0.66, 0.18, 0.47))):
        part(desk.obj, f"PawPad{i}", desk.point(x, 2.75, z), (0.05, diameter, diameter),
             "ADFFCE", yaw=desk.yaw, roll=90, shape="cylinder", collide=False)
    review_fixture(desk)


def plot_palette(lot, side):
    # Measured on the mat's ground plane in the 1122 × 659 home reference.
    palette = lot.child("BasePalette", -side * 10.9 * HUB_SCALE, 0, -5.75)
    palette.obj.set("class", "Folder")
    palette.solid("PaletteMat", (0, 0.035, 0), (7.00, 0.07, 3.10), "51576A", collide=False)
    palette.solid("PaletteInset", (0, 0.075, 0), (6.34, 0.016, 2.63), "202331", collide=False)
    for index, color in enumerate(SWATCHES):
        row, column = divmod(index, 5)
        disc = part(
            palette.obj,
            f"Swatch{index + 1:02d}",
            palette.point((column - 2) * 1.07, 0.108, (row - 1) * 0.89),
            (0.05, 0.95, 0.83),
            color,
            yaw=palette.yaw,
            roll=90,
            shape="cylinder",
            collide=False,
        )
        disc.find("Properties/bool[@name='CanQuery']").text = "true"


def pen(plots, number, side, z):
    lot = Frame(plots, f"Plot{number:02d}", (side * GATE_X, 0, z), side * 90)
    arrival = part(lot.obj, "PlayerArrival", (side * (GATE_X - 14), 0, z), (6, 0.2, 6), INK, yaw=180, collide=False)
    prop(arrival.find("Properties"), "float", "Transparency", 1)
    color = PLOT_COLORS[number - 1]
    accents = lot.child("AccentParts", 0, 0, 0)
    accents.obj.set("class", "Folder")
    # The broad color band and slate edge stay continuous around the pen's open sandy floor.
    depth = 80 * HUB_SCALE
    stud(lot.solid("PlotApron", (0, -0.11, depth / 2), (PLOT_WIDTH, 0.50, PLOT_DEPTH), STONE))
    accents.solid("PlotBand", (0, 0.17, depth / 2), (58.4 * HUB_SCALE, 0.10, 85.8 * HUB_SCALE), color)
    stud(lot.solid("PenFloor", (0, 0.255, depth / 2), (53.98 * HUB_SCALE, 0.13, 79.99 * HUB_SCALE), FLOOR))
    fence = lot.child("Enclosure", 0, 0.29, 0)
    post_x = 27 * HUB_SCALE
    gate_x = 6.7
    rail_span = 16 * HUB_SCALE
    front_span = post_x - gate_x
    front_mid = (post_x + gate_x) / 2
    for s in (-1, 1):
        x = s * post_x
        # Painted cap strips run along the timber rails. Leave the posts, stone and exercise mat neutral.
        accents.solid(f"SideCap{s}", (x, 2.675, depth / 2), (0.66, 0.15, depth), color, collide=False)
        accents.solid(f"FrontCap{s}", (s * front_mid, 2.675, 0), (front_span, 0.15, 0.66), color, collide=False)
        for start in range(0, 80, 16):
            fence.asset("PenRail", (x, 0, start * HUB_SCALE + rail_span / 2), yaw=s * 90, scale=(rail_span / 12, 1, 1))
        for start in range(0, 81, 16):
            z_post = start * HUB_SCALE
            fence.asset("PenPost", (x, 0, z_post))
            fence.hull(f"Upright{s}_{start}", (x, 1.40, z_post), (0.96, 2.81, 0.96))
        fence.asset("PenRail", (s * front_mid, 0, 0), scale=(front_span / 12, 1, 1))
        fence.asset("PenGatePost", (s * gate_x, 0, 0))
        fence.hull(f"GatePier{s}", (s * gate_x, 1.58, 0), (1.40, 3.16, 1.16))
        fence.asset("PenRail", (s * post_x / 2, 0, depth), scale=(post_x / 12, 1, 1))
        for y in (1.04, 2.13):
            fence.hull(f"SideRail{s}_{y}", (x, y, depth / 2), (0.43, 0.44, depth))
            fence.hull(f"FrontRail{s}_{y}", (s * front_mid, y, 0), (front_span, 0.44, 0.43))
    fence.asset("PenPost", (0, 0, depth))
    accents.solid("RearCap", (0, 2.675, depth), (post_x * 2, 0.15, 0.66), color, collide=False)
    for y in (1.04, 2.13):
        fence.hull(f"RearRail{y}", (0, y, depth), (post_x * 2, 0.44, 0.43))
    fence.tablet("PenGatePlate", (-side * front_mid, 2.04, -0.42), (7.5, 1.82), f"PEN {number:02d}", INK, CREAM)
    shelter(lot, number)
    pen_management(lot)
    deadlift_station(lot, side)
    plot_palette(lot, side)


def shop_ring(stall, color, core):
    marker = stall.solid("InteractionRing", (0, 0.072, -6.35), (24, 0.04, 24), color, collide=False)
    prop(marker.find("Properties"), "float", "Transparency", 1)
    surface = ET.SubElement(marker, "Item", {"class": "SurfaceGui"})
    props = ET.SubElement(surface, "Properties")
    prop(props, "string", "Name", "RingFace")
    prop(props, "token", "Face", 1)
    prop(props, "token", "SizingMode", 1)
    prop(props, "float", "PixelsPerStud", 32)
    prop(props, "float", "MaxDistance", world_ui_cutoff("InteractionRing"))
    prop(props, "float", "LightInfluence", 0)
    # Concentric transparent strokes give a lit rim while the lawn shows through the entire center.
    for index, (width, alpha, tint) in enumerate(((32, 0.81, color), (19, 0.51, color), (8, 0.01, core))):
        ring = ET.SubElement(surface, "Item", {"class": "Frame"})
        props = ET.SubElement(ring, "Properties")
        prop(props, "float", "BackgroundTransparency", 1)
        prop(props, "int", "BorderSizePixel", 0)
        prop(props, "int", "ZIndex", index + 1)
        for key, scale in (("Position", 0.033), ("Size", 0.934)):
            size = ET.SubElement(props, "UDim2", name=key)
            for axis, val in (("XS", scale), ("XO", 0), ("YS", scale), ("YO", 0)):
                ET.SubElement(size, axis).text = str(val)
        corner = ET.SubElement(ET.SubElement(ring, "Item", {"class": "UICorner"}), "Properties")
        radius = ET.SubElement(corner, "UDim", name="CornerRadius")
        ET.SubElement(radius, "S").text = "0.5"
        ET.SubElement(radius, "O").text = "0"
        stroke = ET.SubElement(ET.SubElement(ring, "Item", {"class": "UIStroke"}), "Properties")
        prop(stroke, "token", "ApplyStrokeMode", 1)
        prop(stroke, "float", "Thickness", width)
        prop(stroke, "float", "Transparency", alpha)
        rgb = ET.SubElement(stroke, "Color3", name="Color")
        for k, a in enumerate("RGB"):
            ET.SubElement(rgb, a).text = str(int(tint[k * 2 : k * 2 + 2], 16) / 255)


def shop_title(stall, title, height, color):
    anchor = stall.solid("ShopName", (0, height, -3.55), (0.15, 0.15, 0.15), color, collide=False)
    prop(anchor.find("Properties"), "float", "Transparency", 1)
    # Stud-sized root (Scale components are studs on a BillboardGui), zero pixel
    # offsets, occluded by walls, hidden past the plaza sightline.
    gui = ET.SubElement(anchor, "Item", {"class": "BillboardGui"})
    props = ET.SubElement(gui, "Properties")
    prop(props, "string", "Name", "TitleBillboard")
    prop(props, "float", "MaxDistance", world_ui_cutoff("ShopName"))
    prop(props, "bool", "AlwaysOnTop", "false")
    prop(props, "float", "LightInfluence", 0)
    size = ET.SubElement(props, "UDim2", name="Size")
    for axis, value in (("XS", 16.4), ("XO", 0), ("YS", 3.25), ("YO", 0)):
        ET.SubElement(size, axis).text = str(value)
    label = ET.SubElement(ET.SubElement(gui, "Item", {"class": "TextLabel"}), "Properties")
    prop(label, "float", "BackgroundTransparency", 1)
    prop(label, "float", "TextStrokeTransparency", 0)
    prop(label, "bool", "TextScaled", "true")
    prop(label, "token", "Font", 20)
    prop(label, "string", "Text", title)
    size = ET.SubElement(label, "UDim2", name="Size")
    for axis, value in (("XS", 1), ("XO", 0), ("YS", 1), ("YO", 0)):
        ET.SubElement(size, axis).text = str(value)
    for name, rgb in (("TextColor3", color), ("TextStrokeColor3", "242339")):
        tint = ET.SubElement(label, "Color3", name=name)
        for k, a in enumerate("RGB"):
            ET.SubElement(tint, a).text = str(int(rgb[k * 2 : k * 2 + 2], 16) / 255)


def vendor(parent, name, asset, x, z, theme, title_color, rim, light):
    yaw = math.degrees(math.atan2(x, z - MARKET_APPROACH_Z))
    stall = Frame(parent, name, (x, 0, z), yaw)
    stall.asset(asset)
    shop_title(stall, theme, 18.95 if theme == "Potions" else 12.95, title_color)
    shop_ring(stall, rim, light)
    for hull_name, pos, size in (
        ("Foundation", (0, 0.15, 0.14), (19.8, 0.30, 12.58)),
        ("FrontStep", (0, 0.105, -6.84), (15.67, 0.21, 2.39)),
        ("Threshold", (0, 0.068, -8.26), (12.68, 0.136, 0.78)),
        ("CounterHull", (0, 1.935, -2.65), (16.58, 3.27, 2.65)),
        ("RearCounterHull", (0, 2.18, 3.34), (14.35, 3.75, 1.67)),
    ):
        stall.hull(hull_name, pos, size)
    for s in (-1, 1):
        stall.hull(f"SideCounter{s}", (s * 7.60, 1.87, 0.58), (1.50, 3.14, 5.16))
        for post_z in (-3.03, 3.45):
            stall.hull(f"AwningPost{s}_{post_z}", (s * 7.60, 6.36, post_z), (0.72, 6.13, 0.69))


def record_board(parent, x, z, theme, tone):
    yaw = math.degrees(math.atan2(x, z - MARKET_APPROACH_Z))
    board = Frame(parent, theme.replace(" ", "") + "Board", (x, 0, z), yaw, scale=1.18)
    board.solid("Plinth", (0, 0.42, 0), (15.0, 0.84, 4.15), SLATE)
    for side in (-1, 1):
        board.solid(f"Support{side}", (side * 5.42, 5.8, 0.20), (1.02, 10.2, 1.2), SLATE)
    board.solid("Case", (0, 8.95, 0), (14.6, 12.65, 1.16), INK)
    board.tablet("Category", (0, 13.45, -0.64), (13.6, 2.70), theme.upper(), tone, CREAM)
    board.tablet("EmptyStandings", (0, 8.5, -0.64), (11.90, 1.8), "No records yet", INK, CREAM)


def battlement(parent, name, center, yaw, width, height, depth):
    """The authored mesh is 32 × 32 × 14; its narrow shoulders step away from the plaza."""
    parent.asset("YardBattlement", center, yaw=yaw, scale=(width / 32, height / 32, depth / 14), name=name)


def grass_bank(parent, name, origin, yaw, width, height, handedness):
    """Expose the soil horizon where a planted shoulder projects out of a stone bluff."""
    bank = parent.child(name, *origin, yaw=yaw)
    for j, (x, z, length, h, d) in enumerate(
        (
            (-handedness * width * 0.16, 0, width * 0.68, height, 10.6),
            (handedness * width * 0.31, 1.1, width * 0.39, height * 0.71, 9.5),
        )
    ):
        base = h * 0.46
        seam = h * (0.19 if j == 0 else 0.25)
        stud(
            bank.solid(f"Bedrock{j}", (x, base / 2 - 0.1, z - 0.14), (length, base + 0.2, d - 0.35), "A3A4A9"),
            ("Front", "Left", "Right"),
        )
        stud(
            bank.solid(f"DarkSoil{j}", (x, base + seam / 2, z), (length, seam, d), "825334"),
            ("Front", "Left", "Right"),
        )
        topsoil = h - base - seam
        stud(
            bank.solid(
                f"Topsoil{j}",
                (x + handedness * 0.18, h - topsoil / 2, z + 0.19),
                (length - 0.3, topsoil, d),
                "A6683F" if j == 0 else "99633F",
            ),
            ("Front", "Left", "Right"),
        )
        stud(
            bank.solid(
                f"GrassyShoulder{j}",
                (x + handedness * 0.17, h + 0.40, z + 0.16),
                (length + 0.36, 0.80, d + 0.52),
                "87D54C",
            ),
            ("Top", "Front"),
        )


def backdrop(hub):
    border = Frame(hub, "MeadowBluffs", (0, 0, START_Z), horizontal=HUB_SCALE)
    # The stepped meshes overlap in silhouette, but individual rock toes can recede
    # behind the edge of the playable floor. Back all three ranges at ground and eye level.
    stud(border.solid("BluffGround", (0, -1.25, 107), (408, 2.16, 326), "86C44F", collide=False))
    stud(border.solid("BackRockReturn", (0, 15.5, -16), (379, 35, 13), "999AA5", collide=False), ("Back",))
    # Where the two ranges meet, a deep rear course closes sightlines through the low front terraces.
    for side in (-1, 1):
        stud(
            border.solid(f"SideRockReturn{side}", (side * 166, 15.5, 123), (14, 35, 294), "999AA5", collide=False),
            ("Left" if side > 0 else "Right",),
        )
        stud(
            border.solid(f"EndRockReturn{side}", (side * 155, 15.5, 262.5), (25, 35, 6), "999AA5", collide=False),
            ("Front",),
        )
        for i, (a, b) in enumerate(pairwise((0, 43, 80, 122, 165, 210, 264))):
            heights = (52, 44, 63, 50, 66, 57)
            x = side * (154 + (0, 3.5, 0.8, 2.6, 0, 1.5)[i])
            battlement(
                border,
                f"InnerSide{side}_{i}",
                (x, -0.35, (a + b) / 2),
                side * 90,
                b - a + 0.7,
                heights[(i + (side + 1)) % 6],
                18,
            )
        for i, (a, b) in enumerate(pairwise((-20, 32, 83, 142, 197, 268))):
            x = side * (177 + (3, 1, 4, 0, 2)[i])
            battlement(
                border,
                f"UpperSide{side}_{i}",
                (x, -0.35, (a + b) / 2),
                side * 90,
                b - a + 1.0,
                (81, 72, 88, 76, 90)[(i + (side + 1)) % 5],
                29,
            )
        for j, (z, span, height) in enumerate(((33, 31, 24), (107, 35, 31), (179, 34, 28), (238, 42, 34))):
            # Offset the exposures on facing hills. Broad reaches of bare stone separate them.
            grass_bank(
                border,
                f"PlantedSide{side}_{j}",
                (side * 146.8, 0, z + side * (5 + j % 2 * 4)),
                side * (90 + (3, -3, 2, -4)[j]),
                span,
                height + (j % 2) * side * 2,
                side,
            )
        border.hull(f"SideLimit{side}", (side * 151.5, 39, 131), (3.0, 80, 264))
    cuts = (-155, -108, -68, -25, 20, 67, 111, 155)
    for i, (a, b) in enumerate(pairwise(cuts)):
        battlement(
            border,
            f"InnerHome{i}",
            ((a + b) / 2, -0.35, -7.6 - i % 3),
            180,
            b - a + 1.0,
            (53, 61, 45, 55, 64, 51, 58)[i],
            17,
        )
    cuts = (-193, -137, -87, -29, 32, 79, 139, 193)
    for i, (a, b) in enumerate(pairwise(cuts)):
        battlement(
            border,
            f"UpperHome{i}",
            ((a + b) / 2, -0.35, -27.0 - i % 2 * 3),
            180,
            b - a + 1.0,
            (80, 72, 84, 77, 90, 75, 83)[i],
            27,
        )
    border.hull("HomeLimit", (0, 39, -1.5), (300, 80, 3))
    for j, (x, z, width, height) in enumerate(((-114, -4.7, 38, 25), (-20, -2.3, 43, 33), (76, -4.5, 30, 22))):
        grass_bank(border, f"PlantedHome{j}", (x, 0, z), 180 + (3, -4, 2)[j], width, height, (-1) ** j)


def field_gate(hub):
    gate = Frame(hub, "FieldEntrance", (0, 0, YARD_ENTRANCE_Z))
    gate.asset("BrickYardEntrance")
    gate.tablet("Destination", (0, 36.75, -4.35), (24.6, 3.3), "CALIBRATION YARD", "253D32", CREAM)
    for side in (-1, 1):
        gate.hull(f"PylonHull{side}", (side * 23.5, 16.5, 0), (9, 33, 8.3))
        for i, (x, y) in enumerate(((21.30, 6.5), (22.55, 13.5), (21.30, 20.5))):
            gate.solid(
                f"GateLight{side}_{i}", (side * x, y, -4.19), (1.18, 1.18, 0.12), "A0F05C", "neon", collide=False
            )
    gate.hull("LintelHull", (0, 37, 0), (56, 8, 7.8))
    shoulders = Frame(hub, "GateEmbankments", (0, 0, YARD_ENTRANCE_Z))
    # Keep the gateway opening and fit the shoulders to the narrower plaza.
    inner, outer = 27.6, HUB_WIDTH / 2 + 3 * HUB_SCALE
    cuts = (inner, inner + (outer - inner) * 0.21, inner + (outer - inner) * 0.52, outer)
    for side in (-1, 1):
        for i, ((a, b), height) in enumerate(zip(pairwise(cuts), (12, 24, 48))):
            x = side * (a + b) / 2
            battlement(shoulders, f"Shoulder{side}_{i}", (x, -0.35, 1.5), 0, b - a + 0.65, height, 10 + i * 1.8)
            shoulders.hull(f"ShoulderHull{side}_{i}", (x, height / 2 - 0.35, 0.95), (b - a, height, 2.7))
        grass_bank(
            shoulders,
            f"PlantedFieldShoulder{side}",
            (side * 113 * HUB_SCALE, 0, -3.2),
            side * 4,
            (45 if side < 0 else 35) * HUB_SCALE,
            31 if side < 0 else 26,
            side,
        )


def build_hub(parent):
    hub = model(parent, "Hub")
    stud(plate(hub, "CampusFloor", 0, START_Z + HUB_DEPTH / 2, HUB_WIDTH, HUB_DEPTH, TURF))
    backdrop(hub)
    plots = model(hub, "Plots")
    for row, z in enumerate(ROW_CENTERS):
        for col, side in enumerate((-1, 1)):
            pen(plots, row * 2 + col + 1, side, z)
    market = model(hub, "VendorCourt")
    vendor(market, "TrailCounter", "BrickTrailShop", 37, 243, "Trails", "FF96DF", "FF84D9", "FFD2F1")
    vendor(market, "AuraCounter", "BrickAuraShop", -38, 245, "Auras", "6FEFEB", "44E6F0", "AFFFFF")
    vendor(market, "SupplyCounter", "BrickPotionShop", -68, 238, "Potions", "D4ABFF", "BC88FA", "F2E9FF")
    record_board(market, 57, 243, "Pen income", TEAL)
    record_board(market, -98, 235, "Total power", "7952A0")
    from world_offers import build_offers

    build_offers(hub)
    field_gate(hub)
    return hub
