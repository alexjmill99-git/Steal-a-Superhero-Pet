"""Hub offer displays: the four limited pack showcases and the featured pet stand.

Reference A 00:06-00:12 and B 00:16-00:32 show floor-standing pack displays on the hub lawn.
Each has a stepped pedestal: a yellow-lipped indigo base, a violet riser with a yellow cap and
a dark front wedge carrying a thick green capsule reading "Buy! (R$) price (?)". A tall foil
pack stands upright on the riser inside a sunburst in the set's colour. Above it floats an arc
of overlapping sample cards, the centre card largest and highest and the side cards smaller,
lower and turned in. The pack name floats over the arc in a pixel font.
A 07:38-07:43 shows the limited card stand beside the Trails stall: the same stepped pedestal,
a giant card leaned back on a yellow rail inside an orange sunburst and a steep Buy R$999
capsule. "<left> / <total> LEFT" sits small above a large LIMITED!.

The static model carries the geometry, prices and tagged empty art faces. The client's
SpawnOfferController mounts the wrapper art and the shared pet cards into those faces and
adds the inspect prompt. Prices come from reference-analysis/build/04-release-catalog.md.
"""

import base64
import math
import xml.etree.ElementTree as ET

from build_review_world import attributes, number, part, prop
from world_art import stud, world_ui_cutoff

PLINTH = "F4D23C"
PEDESTAL = "2F2A78"
RISER = "5A35C8"
WEDGE = "1D1A45"
PILL = "3FD45A"
PILL_RIM = "1C8F37"
PILL_CHIP = "1E8C36"
PILL_INK = "145A24"
CREAM = "FFF6DD"
OUTLINE = "1E1838"
FACE = {"Top": 1, "Back": 2, "Front": 5}
FONT_ARCADE = 13
FONT_FREDOKA = 26

# Limited sets (build/04-release-catalog.md "Limited collections") on the lawn either side of
# the centre aisle. A 00:06 sees the Dominus display ahead-right of spawn and A 00:11 the
# Korblox one ahead-left, so the first pair sits between the first and second plot rows.
LIMITED_SETS = (
    ("BellTowerShowcase", "Bell Tower Court", 149, ("L04", "L05", "L06", "L07", "L08"), "D8494F", (-18.5, 117)),
    ("TempestShowcase", "Three Tempests", 299, ("L01", "L02", "L03"), "4FB3EA", (18.5, 117)),
    ("PolarShowcase", "Polar Soundings", 129, ("L09", "L10", "L11", "L12", "L13"), "93E1F7", (-18.5, 173)),
    ("SunfoilShowcase", "Sunfoil Guild", 79, ("L14", "L15", "L16", "L17", "L18"), "EDB83A", (18.5, 173)),
)
FEATURED = ("FeaturedStand", "Razorlynx", 999, "F01", 1499, (82, 236))
FEATURED_RAYS = "FF9A2E"
TURN = 25  # degrees each showcase turns from facing spawn toward the centre aisle


# --- small XML helpers ---------------------------------------------------------------------

def _color(props, name, hex_rgb):
    rgb = ET.SubElement(props, "Color3", name=name)
    for axis, start in zip("RGB", (0, 2, 4)):
        ET.SubElement(rgb, axis).text = number(int(hex_rgb[start:start + 2], 16) / 255)


def _item(parent, kind, name):
    node = ET.SubElement(parent, "Item", {"class": kind})
    props = ET.SubElement(node, "Properties")
    prop(props, "string", "Name", name)
    return node, props


def _udim2(props, key, xs, ys):
    dim = ET.SubElement(props, "UDim2", name=key)
    for axis, value in (("XS", xs), ("XO", 0), ("YS", ys), ("YO", 0)):
        ET.SubElement(dim, axis).text = number(value)


def _rect(props, position, size):
    _udim2(props, "Position", *position)
    _udim2(props, "Size", *size)
    prop(props, "int", "BorderSizePixel", 0)


def _corner(parent, scale):
    _, props = _item(parent, "UICorner", "Corner")
    dim = ET.SubElement(props, "UDim", name="CornerRadius")
    ET.SubElement(dim, "S").text = number(scale)
    ET.SubElement(dim, "O").text = "0"


def _box(parent, name, position, size, back, *, corner=None, transparency=0):
    node, props = _item(parent, "Frame", name)
    _rect(props, position, size)
    _color(props, "BackgroundColor3", back)
    prop(props, "float", "BackgroundTransparency", transparency)
    if corner is not None:
        _corner(node, corner)
    return node, props


def _text(parent, name, words, position, size, ink, *, font=FONT_FREDOKA, stroke=OUTLINE):
    node, props = _item(parent, "TextLabel", name)
    _rect(props, position, size)
    prop(props, "string", "Text", words)
    prop(props, "token", "Font", font)
    prop(props, "bool", "TextScaled", "true")
    _color(props, "TextColor3", ink)
    prop(props, "float", "BackgroundTransparency", 1)
    if stroke:
        prop(props, "float", "TextStrokeTransparency", 0)
        _color(props, "TextStrokeColor3", stroke)
    return node


def _tint(hex_rgb, toward="FFFFFF", amount=0.5):
    a = [int(hex_rgb[i:i + 2], 16) for i in (0, 2, 4)]
    b = [int(toward[i:i + 2], 16) for i in (0, 2, 4)]
    return "".join(f"{round(x + (y - x) * amount):02X}" for x, y in zip(a, b))


def _ghost(item):
    """Decoration only: casts no shadow (it is already noncolliding and unqueryable)."""
    prop(item.find("Properties"), "bool", "CastShadow", "false")
    return item


def surface(carrier, name, role, face="Front", density=40, light=0.15, brightness=None):
    """A fixed-face, fixed-density surface with the role's camera cutoff."""
    node, props = _item(carrier, "SurfaceGui", name)
    prop(props, "token", "Face", FACE[face])
    prop(props, "token", "SizingMode", 1)  # PixelsPerStud
    prop(props, "float", "PixelsPerStud", density)
    prop(props, "float", "MaxDistance", world_ui_cutoff(role))
    prop(props, "float", "LightInfluence", light)
    if brightness is not None:
        prop(props, "float", "Brightness", brightness)
    return node


def billboard(frame, name, pos, size_studs, role):
    """Stud-sized billboard root with zero pixel offsets, occluded by walls, cut off at its role's range."""
    anchor = frame.solid(name, pos, (0.15, 0.15, 0.15), CREAM, collide=False)
    prop(anchor.find("Properties"), "float", "Transparency", 1)
    _ghost(anchor)
    gui, props = _item(anchor, "BillboardGui", name + "Billboard")
    prop(props, "float", "MaxDistance", world_ui_cutoff(role))
    prop(props, "bool", "AlwaysOnTop", "false")
    prop(props, "float", "LightInfluence", 0)
    _udim2(props, "Size", *size_studs)
    return gui


# --- rotation helpers ----------------------------------------------------------------------

def _ry(deg):
    a = math.radians(deg)
    return ((math.cos(a), 0, math.sin(a)), (0, 1, 0), (-math.sin(a), 0, math.cos(a)))


def _rx(deg):
    a = math.radians(deg)
    return ((1, 0, 0), (0, math.cos(a), -math.sin(a)), (0, math.sin(a), math.cos(a)))


def _mul(a, b):
    return tuple(tuple(sum(a[r][k] * b[k][c] for k in range(3)) for c in range(3)) for r in range(3))


def _oriented(parent, name, pos, size, color, rotation, material="smooth", *, shape="block"):
    """A noncolliding part with an explicit rotation matrix (for capsule caps on a slope)."""
    item = part(parent, name, pos, size, color, material, collide=False, shape=shape)
    cframe = item.find("Properties").find("CoordinateFrame[@name='CFrame']")
    for row in range(3):
        for col in range(3):
            cframe.find(f"R{row}{col}").text = number(rotation[row][col])
    return item


def tilted(frame, name, pos, size, color, pitch, *, roll=0, collide=False, material="smooth"):
    """A part in the frame's coordinates, leaned back by pitch and turned in its own plane by roll."""
    return part(
        frame.obj, name, frame.point(*pos), frame.dimensions(size), color, material,
        yaw=frame.yaw, pitch=pitch, roll=roll, collide=collide,
    )


def _behind(point, pitch, distance):
    """Point moved `distance` straight behind a board leaned back by pitch."""
    p = math.radians(pitch)
    return (point[0], point[1] - distance * math.sin(p), point[2] + distance * math.cos(p))


# --- shared display pieces -----------------------------------------------------------------

def pedestal(frame, width, depth, riser, wedge_depth):
    """Yellow-lipped base, violet riser with a yellow cap and a dark front wedge.

    The base runs from z = -depth/2 to +depth/2. `riser` is (width, height, depth) against the
    back edge. Returns the cap's top height, the riser's z centre and the wedge
    (front z, back z, base y, rise) that carries the Buy capsule.
    """
    stud(frame.solid("Plinth", (0, 0.175, 0), (width + 0.5, 0.35, depth + 0.5), PLINTH))
    stud(frame.solid("Pedestal", (0, 0.65, 0), (width, 0.6, depth), PEDESTAL))
    base_top = 0.95
    rw, rh, rd = riser
    rz = depth / 2 - rd / 2 - 0.4
    stud(frame.solid("Riser", (0, base_top + rh / 2, rz), (rw, rh, rd), RISER), ("Top", "Front", "Left", "Right"))
    stud(frame.solid("RiserCap", (0, base_top + rh + 0.15, rz), (rw + 0.3, 0.3, rd + 0.3), PLINTH))
    front, back = rz - rd / 2 - wedge_depth, rz - rd / 2
    part(
        frame.obj, "Wedge", frame.point(0, base_top + rh / 2, (front + back) / 2),
        frame.dimensions((width - 1.6, rh, wedge_depth)), WEDGE, kind="WedgePart", yaw=frame.yaw,
    )
    return base_top + rh + 0.3, rz, (front, back, base_top, rh)


def buy_capsule(frame, wedge, length, height, price, *, details):
    """Thick green capsule lying on the wedge slope: rim, body and a face reading Buy! (R$) price (?)."""
    front, back, base, rise = wedge
    slope = math.degrees(math.atan2(rise, back - front))
    s = math.radians(slope)
    up = (0, math.sin(s), math.cos(s))       # along the slope, toward the riser
    normal = (0, math.cos(s), -math.sin(s))  # off the slope, toward the approaching player
    mid = (0, base + rise / 2, (front + back) / 2)
    plate = _mul(_ry(frame.yaw), _rx(90 - slope))
    cap = _mul(plate, _ry(90))  # cylinder axis (local X) along the slope normal

    def at(u, w):
        local = tuple(m + w * n for m, n in zip(mid, normal))
        return frame.point(local[0] + u, local[1], local[2])

    group = frame.child("BuyCapsule", 0, 0, 0)
    group.obj.set("class", "Folder")
    body = length - height
    for name, color, grow, w0, thick in (("Rim", PILL_RIM, 0.36, 0.0, 0.32), ("Body", PILL, 0.0, 0.32, 0.32)):
        h = height + grow
        w = w0 + thick / 2
        _ghost(_oriented(group.obj, name, at(0, w), (body, h, thick), color, plate))
        for side in (-1, 1):
            _ghost(_oriented(group.obj, f"{name}Cap{'L' if side < 0 else 'R'}", at(side * body / 2, w),
                             (thick, h, h), color, cap, shape="cylinder"))
    face = _oriented(group.obj, "BuyPlate", at(0, 0.665), (length, height, 0.05), PILL, plate)
    prop(face.find("Properties"), "float", "Transparency", 1)
    _ghost(face)
    gui = surface(face, "BuyPlateFace", "OfferPrice", density=48, light=0.05)
    end = 0.86 if details else 0.95
    _text(gui, "Buy", "Buy!", (0.06, 0.1), (0.36, 0.8), "FFFFFF", stroke=PILL_INK)
    chip, _ = _box(gui, "Price", (0.43, 0.16), (end - 0.43, 0.68), PILL_CHIP, corner=0.5)
    glyph, _ = _box(chip, "Robux", (0.07, 0.17), (0.2, 0.66), PILL_CHIP, corner=0.3, transparency=1)
    _, stroke = _item(glyph, "UIStroke", "Edge")
    _color(stroke, "Color", "FFFFFF")
    prop(stroke, "float", "Thickness", 4)
    _box(glyph, "Hole", (0.33, 0.33), (0.34, 0.34), "FFFFFF", corner=0.2)
    _text(chip, "Amount", f"{price:,}", (0.32, 0.06), (0.62, 0.88), "FFFFFF", stroke=PILL_INK)
    if details:
        mark, _ = _box(gui, "Details", (0.875, 0.24), (0.085, 0.52), PILL_CHIP, corner=0.5)
        _text(mark, "Mark", "?", (0.15, 0.1), (0.7, 0.8), "FFFFFF", stroke=PILL_INK)
    return face


def ray_burst(frame, name, center, span, color, pitch=0, *, start=-25, stop=205, count=13):
    """Flat sunburst on a hidden panel behind the art; rays fade outward like the reference glow."""
    panel = tilted(frame, name, center, (span, span, 0.05), color, pitch)
    prop(panel.find("Properties"), "float", "Transparency", 1)
    _ghost(panel)
    gui = surface(panel, name + "Face", "OfferArt", density=10, light=0, brightness=2.2)
    for i in range(count):
        theta = start + (stop - start) * i / (count - 1)
        t = math.radians(theta)
        width = 0.085 if i % 2 == 0 else 0.045
        ray, rprops = _box(gui, f"Ray{i + 1}", (0.5 + 0.25 * math.cos(t), 0.5 - 0.25 * math.sin(t)), (0.5, width), color)
        anchor = ET.SubElement(rprops, "Vector2", name="AnchorPoint")
        ET.SubElement(anchor, "X").text = "0.5"
        ET.SubElement(anchor, "Y").text = "0.5"
        prop(rprops, "float", "Rotation", -theta)
        _, gprops = _item(ray, "UIGradient", "Fade")
        ET.SubElement(gprops, "NumberSequence", name="Transparency").text = "0 0.05 0 0.5 0.45 0 1 1 0 "
    return panel


def tag(frame, kind, key, price, extra=None):
    props = frame.obj.find("Properties")
    prop(props, "token", "ModelStreamingMode", 1)  # Atomic: art faces stream in with their carriers.
    prop(props, "BinaryString", "Tags", base64.b64encode(b"SpawnOffer").decode("ascii"))
    values = {"OfferKind": kind, "OfferKey": key, "OfferPrice": price}
    values.update(extra or {})
    attributes(frame.obj, values)


# --- displays ------------------------------------------------------------------------------

# Arc slots above the wrapper, left to right as the viewer sees them:
# (viewer-right offset, drop below the centre card, distance behind it, scale, roll, turn-in).
# Rolls lean each top outward; turns face the side cards back toward the middle.
ARC = {
    3: ((-5.8, 0.8, 0.35, 0.74, -9, -12), (0, 0, 0, 1.0, 0, 0), (5.8, 0.8, 0.35, 0.74, 9, 12)),
    5: (
        (-10.2, 2.0, 0.7, 0.58, -17, -20), (-5.8, 0.8, 0.35, 0.74, -9, -12), (0, 0, 0, 1.0, 0, 0),
        (5.8, 0.8, 0.35, 0.74, 9, 12), (10.2, 2.0, 0.7, 0.58, 17, 20),
    ),
}


def pack_showcase(parent, name, title, price, cards, accent, xz):
    from world_hub import Frame

    x, z = xz
    # Face spawn (-Z), turned toward the centre aisle so the art reads from the path.
    frame = Frame(parent, name, (x, 0, z), -TURN if x < 0 else TURN)
    top, rz, wedge = pedestal(frame, 12.2, 9.0, (8.0, 2.2, 3.4), 3.6)
    buy_capsule(frame, wedge, 9.3, 2.9, price, details=True)

    # Upright foil wrapper (DispatchFoil 640 x 944) between crimped seals.
    pack_w, pack_h, crimp = 6.4, 6.4 * 944 / 640, 0.5
    pack_z = rz + 0.2
    pack_mid = top + crimp + pack_h / 2
    tilt = 3
    board = tilted(frame, "PackBoard", (0, pack_mid, pack_z), (pack_w, pack_h, 0.3), "2A2350", tilt, collide=True)
    surface(board, "PackFace", "OfferArt", density=48, light=0.08)
    for label, y in (("CrimpBottom", top + crimp / 2), ("CrimpTop", top + crimp * 1.5 + pack_h)):
        lean = (y - pack_mid) * math.tan(math.radians(tilt))
        strip = tilted(frame, label, (0, y, pack_z + lean), (pack_w + 0.2, crimp, 0.34), "C9CCD8", tilt,
                       material="metal")
        gui = surface(strip, label + "Face", "OfferArt", density=20, light=0.3)
        for i in range(12):
            _box(gui, f"Ridge{i + 1}", (i / 12 + 0.01, 0), (1 / 24, 1), "8E92A3")
    ray_burst(frame, "PackRays", (0, pack_mid, pack_z + 0.6), 21, _tint(accent, amount=0.35), tilt)

    # Arc of sample cards (4:5 like every pet portrait), floating just above the wrapper. A 00:06 draws
    # the centre card wider than the pack.
    card_w, card_h = 7.4, 9.25
    centre_y = top + 2 * crimp + pack_h - 0.4 + card_h / 2
    fan = frame.child("CardFan", 0, 0, 0)
    fan.obj.set("class", "Folder")
    for i, (card, slot) in enumerate(zip(cards, ARC[len(cards)], strict=True)):
        right, drop, back, scale, roll, turn = slot
        # The frame faces local -Z, so the viewer's right is local -X and a positive roll
        # leans the top toward the viewer's right.
        sample = part(
            fan.obj, f"Card{i + 1}", frame.point(-right, centre_y - drop, pack_z - 0.45 + back),
            frame.dimensions((card_w * scale, card_h * scale, 0.14)), "1C2340",
            yaw=frame.yaw - turn, pitch=4, roll=roll, collide=False,
        )
        _ghost(sample)
        attributes(sample, {"CardId": card})
        surface(sample, "CardFace", "OfferCard", density=60, light=0.08)

    title_gui = billboard(frame, "PackTitle", (0, centre_y + card_h / 2 + 1.5, pack_z), (16.0, 2.3), "OfferTitle")
    _text(title_gui, "Title", f"{title} Pack", (0, 0), (1, 1), _tint(accent, amount=0.55), font=FONT_ARCADE)
    tag(frame, "limitedPack", title, price, {"OfferCards": ",".join(cards), "OfferTitle": f"{title} Pack"})
    return frame


def featured_stand(parent):
    from world_hub import Frame

    name, title, price, card, stock, (x, z) = FEATURED
    # Face down the aisle toward the plots: A 07:41 meets the card while walking to the stalls.
    yaw = math.degrees(math.atan2(x, z - 200))
    frame = Frame(parent, name, (x, 0, z), yaw)
    top, rz, wedge = pedestal(frame, 12.6, 10.6, (10.4, 1.6, 4.6), 4.4)
    buy_capsule(frame, wedge, 9.8, 3.0, price, details=False)

    # Giant card leaned back on a yellow rail (A 07:42).
    pitch = 18
    card_w, card_h = 9.6, 12.0
    rail_z = rz - 0.6
    stud(frame.solid("CardRail", (0, top + 0.45, rail_z), (card_w + 0.6, 0.9, 1.6), PLINTH))
    p = math.radians(pitch)
    base_y, base_z = top + 0.9, rail_z + 0.1
    mid = (0, base_y + card_h / 2 * math.cos(p), base_z + card_h / 2 * math.sin(p))
    tilted(frame, "CardBack", _behind(mid, pitch, 0.28), (card_w + 0.5, card_h + 0.5, 0.26), "E6B84B", pitch,
           collide=True, material="metal")
    face = tilted(frame, "FeaturedCard", mid, (card_w, card_h, 0.3), "1C2340", pitch)
    attributes(face, {"CardId": card})
    surface(face, "CardFace", "OfferArt", density=36, light=0.08)
    ray_burst(frame, "CardRays", _behind(mid, pitch, 0.9), 24, FEATURED_RAYS, pitch)

    head = billboard(frame, "Headline", (0, base_y + card_h * math.cos(p) + 2.6, base_z + card_h * math.sin(p)),
                     (13.0, 4.6), "OfferTitle")
    # Proposal until the shared allotment is live: show the edition size; the client swaps in
    # "<left> / <total> LEFT" from the server's FeaturedCopiesLeft attribute (05-commerce, Featured stock).
    _text(head, "Stock", f"{stock} COPIES", (0.2, 0), (0.6, 0.3), "FFFFFF", font=FONT_ARCADE)
    _text(head, "Limited", "LIMITED!", (0, 0.3), (1, 0.7), "FFE15A", font=FONT_ARCADE)
    tag(frame, "featured", card, price, {"OfferTitle": title, "OfferStock": stock})
    return frame


def build_offers(hub):
    from build_review_world import model

    offers = model(hub, "SpawnOffers")
    for spec in LIMITED_SETS:
        pack_showcase(offers, *spec)
    featured_stand(offers)
    return offers
