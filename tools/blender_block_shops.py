"""Open-front plaza counters from the shop reference. Blender -Y faces the customer."""

import math
from itertools import pairwise

from blender_field_assets import _loft, _mesh

WHITE = "F7F6FF"
RECEIPT = "DAE6DF"


def box(name, center, size, color, top=None):
    x, y, z = center
    w, d, h = (value / 2 for value in size)
    corners = ((-w, -d), (w, -d), (w, d), (-w, d))
    return _loft(
        name, [[(x + dx, y + dy, z + k) for dx, dy in corners] for k in (-h, h)], [(color,)], top=top or color
    )


def front_badge(name, outline, y, depth, color):
    n = len(outline)
    verts = [(x, plane, z) for plane in (y, y + depth) for x, z in outline]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    faces.extend((i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n))
    return _mesh(name, verts, faces, [color] * len(faces))


def round_face(name, x, z, y, radius, color):
    shape = [(x + radius * math.cos(i * math.tau / 16), z + radius * math.sin(i * math.tau / 16)) for i in range(16)]
    return front_badge(name, shape, y, 0.09, color)


def canopy_stripe(index, color, potion):
    # Canvas folds over the front rail. The lower corners round off into a shallow scallop.
    width = 2.16
    x0, x1 = (index - 4) * width - width / 2, (index - 4) * width + width / 2
    line = (
        ((4.2, 10.14), (-3.44, 10.14), (-4.72, 9.94), (-5.70, 9.39), (-6.16, 8.58))
        if not potion
        else ((3.90, 9.84), (-3.80, 9.84), (-4.74, 9.71), (-5.59, 9.02), (-5.85, 8.52))
    )
    verts = [(x, y, z) for y, z in line for x in (x0, x1)]
    faces = [(i * 2, i * 2 + 2, i * 2 + 3, i * 2 + 1) for i in range(len(line) - 1)]
    end = len(verts) - 2
    y, z = line[-1]
    low = 0.24 if potion else 0.75
    hem = [
        (x0, y, z),
        (x0 + 0.16, y, z - low * 0.68),
        (x0 + 0.42, y, z - low),
        (x1 - 0.42, y, z - low),
        (x1 - 0.16, y, z - low * 0.68),
        (x1, y, z),
    ]
    verts.extend(hem[1:-1])
    faces.append((end, end + 2, end + 3, end + 4, end + 5, end + 1))
    # A second, inset surface makes the roof visible from beneath its overhang.
    n = len(verts)
    verts.extend((x, y + 0.04, z - 0.11) for x, y, z in list(verts))
    faces.extend(tuple(n + i for i in reversed(f)) for f in list(faces))
    for i in range(4):
        for a, b in ((2 * i, 2 * i + 2), (2 * i + 3, 2 * i + 1)):
            faces.append((a, b, b + n, a + n))
    seam = [end, end + 2, end + 3, end + 4, end + 5, end + 1]
    faces.extend((a, b, b + n, a + n) for a, b in pairwise(seam))
    faces.append((0, 1, n + 1, n))
    return _mesh(f"Striped awning {index + 1}", verts, faces, [color] * len(faces))


def bottle(name, x, y, floor, radius, height, body, cork="5E4539"):
    # One closed profile, with a short lip, stopper and readable shoulders.
    sections = (
        (0, 0.76),
        (0.05, 0.95),
        (0.57, 1),
        (0.69, 0.81),
        (0.76, 0.43),
        (0.87, 0.43),
        (0.89, 0.56),
        (0.93, 0.56),
        (0.94, 0.42),
        (1, 0.42),
    )
    loops = [
        [
            (
                x + radius * r * math.cos(i * math.tau / 8 + math.pi / 8),
                y + radius * r * math.sin(i * math.tau / 8 + math.pi / 8),
                floor + level * height,
            )
            for i in range(8)
        ]
        for level, r in sections
    ]
    colors = [(c,) for c in (body, body, body, body, body, WHITE, WHITE, cork, cork)]
    return _loft(name, loops, colors, top=cork)


def register(x, y, z):
    box("Till drawer", (x, y, z + 0.24), (2.12, 1.79, 0.48), "343843")
    box("Till face", (x, y + 0.24, z + 0.73), (1.80, 1.04, 0.62), "262C37")
    box("Register display", (x, y - 0.294, z + 0.80), (1.26, 0.045, 0.24), "92DBCC")
    box("Receipt roll", (x + 0.53, y - 0.51, z + 0.51), (0.54, 0.57, 0.06), RECEIPT)


def shoes(x, color):
    for offset in (-0.46, 0.46):
        center = x + offset
        box("Trail shoe sole", (center, -2.66, 3.71), (0.79, 1.84, 0.18), WHITE)
        box("Trail shoe toe", (center, -3.03, 3.94), (0.73, 1.05, 0.37), color)
        box("Trail shoe heel", (center, -2.22, 4.07), (0.75, 0.75, 0.63), color)
        box("Trail shoe cuff", (center, -2.22, 4.40), (0.53, 0.51, 0.055), "424F68")


def gem(name, x, y, z, scale, color):
    box("Aura sample base", (x, y, z + 0.10), (1.69, 1.51, 0.20), "404B50")
    loop = [
        [
            (
                x + r * scale * math.cos(i * math.tau / 6),
                y + r * scale * math.sin(i * math.tau / 6),
                z + h * scale + 0.2,
            )
            for i in range(6)
        ]
        for h, r in ((0, 0.48), (0.86, 0.70), (1.53, 0.11))
    ]
    _loft(name, loop, [(color,), ("A5EEE7", color)], top="ECFFFC")


def shop(theme):
    aura = theme == "Aura"
    potion = theme == "Potion"
    stripe, dark, top = {
        "Trail": ("E75BB9", "484253", "6A5367"),
        "Aura": ("37D7E8", "505956", "76817A"),
        "Potion": ("9453E6", "302D55", "4A456F"),
    }[theme]
    frame = "716657" if aura else ("56545D" if potion else "645465")
    # A stepped pale apron is visible around and in front of each low U-shaped counter.
    box("DiamondPlate foundation", (0, 0.14, 0.15), (19.8, 12.58, 0.30), "B5BAC8", "CDD1DC")
    box("DiamondPlate front step", (0, -6.84, 0.105), (15.67, 2.39, 0.21), "B5BAC8", "D6D9E2")
    box("DiamondPlate threshold", (0, -8.26, 0.068), (12.68, 0.78, 0.136), "C7CBD7", "DADCE4")
    box("Front counter blocks", (0, -2.65, 1.83), (16.26, 2.43, 3.06), dark)
    box("Countertop", (0, -2.65, 3.465), (16.58, 2.65, 0.21), top)
    for x in (-7.60, 7.60):
        box("Side counter blocks", (x, 0.58, 1.78), (1.22, 5.01, 2.96), dark)
        box("Side counter ledge", (x, 0.58, 3.35), (1.50, 5.16, 0.18), top)
        for y in (-3.03, 3.45):
            box("Square pier", (x, y, 1.72), (1.48, 1.44, 2.84), dark)
            box("Pier cap", (x, y, 3.20), (1.66, 1.61, 0.18), top)
            box("Awning post", (x, y, 6.36), (0.72, 0.69, 6.13), frame)
        if potion:
            box("Sampling shelf", (x * 1.13, -0.23, 3.12), (2.76, 4.22, 0.36), dark)
            box("Shelf front leg", (x * 1.23, -1.64, 1.63), (0.31, 0.38, 2.67), dark)
    box("Rear counter", (0, 3.34, 2.07), (14.00, 1.46, 3.54), dark)
    box("Rear worktop", (0, 3.34, 3.94), (14.35, 1.67, 0.23), top)
    for x in (-7.60, -3.82, 3.82, 7.60):
        box("Front counter pier", (x, -4.00, 1.72), (1.19, 0.45, 2.8), frame)
    box("Front crossbar", (0, -3.02, 9.51), (16.20, 0.46, 0.46), frame)
    box("Rear crossbar", (0, 3.46, 9.75), (16.20, 0.49, 0.49), frame)
    for j in range(9):
        canopy_stripe(j, stripe if j % 2 else WHITE, potion)
    register(5.11, -2.45, 3.57)
    if aura:
        box("DiamondPlate brown backsplash", (0, 3.66, 6.08), (13.87, 0.37, 3.85), "79583E")
        gem("Cyan aura sample", -4.8, -2.60, 3.57, 1.02, "48C9D5")
        gem("Pale aura sample", -2.65, -2.45, 3.57, 0.77, "8CACD8")
    elif potion:
        for i, (x, y, r, h, color) in enumerate(
            (
                (-5.7, -2.66, 0.47, 1.26, "F6C034"),
                (-4.48, -2.59, 0.63, 1.65, "CB67DE"),
                (-3.00, -2.45, 0.45, 1.23, "5DDB92"),
                (-1.49, -2.63, 0.57, 1.70, "529EDA"),
                (1.33, -2.62, 0.43, 1.05, "EE8A3C"),
            )
        ):
            bottle(f"Counter potion {i + 1}", x, y, 3.57, r, h, color)
        for i, (x, color) in enumerate(((-4.3, "42BED0"), (-2.8, "67CDA1"), (1.5, "DA81CA"))):
            bottle(f"Shelf potion {i + 1}", x, 3.29, 4.055, 0.55, 1.43, color)
        # A single chunky purple flask gives the potion counter the skyline marker in the recording.
        box("DiamondPlate bottle board", (0, 1.58, 13.20), (8.62, 0.46, 6.8), "373746")
        bx, bz = -0.35, 12.915
        round_face("Flask dark outline", bx, bz, 1.24, 2.43, "27263A")
        round_face("Flask rim", bx, bz, 1.11, 2.145, "E6F7FA")
        liquid = [
            (bx + 1.845 * math.cos(a * math.pi / 180), bz + 1.845 * math.sin(a * math.pi / 180))
            for a in range(162, 362, 12)
        ]
        front_badge("Purple draught", liquid, 0.98, 0.07, "B432D4")
        front_badge(
            "Bottle neck", [(0.33, 14.175), (1.23, 13.80), (1.995, 15.015), (1.035, 15.51)], 0.99, 0.12, "D7F2F4"
        )
        front_badge(
            "Bottle stopper", [(1.005, 15.375), (1.95, 14.85), (2.295, 15.42), (1.32, 15.975)], 0.90, 0.10, "84D9E8"
        )
        round_face("Bottle glint", -1.305, 13.515, 0.83, 0.375, "FFFFFF")
    else:
        shoes(-4.14, "C85FAD")
        shoes(-1.33, "46A5D2")


def build_assets(kit):
    for theme in ("Trail", "Aura", "Potion"):
        kit.begin(f"Brick{theme}Shop")
        shop(theme)
        kit.finish()
