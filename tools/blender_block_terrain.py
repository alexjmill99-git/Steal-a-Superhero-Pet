"""Squared World 1 terrain modules. Blender X spans the cliff, -Y faces the path."""

import math

from blender_field_assets import _loft

PAINT = {
    "Yard": (("A0A1A8", "A9A8B0", "9598A1", "B1ADB4"), "85D749", "A1E250"),
    "Grove": (("7D7D77", "8B8980", "72796E", "929184"), "63BB49", "82D354"),
    "Mesa": (("DBAB75", "E8B77D", "C79365", "DD9F68"), "F0C284", "F1CB90"),
    "Ice": (("647D9A", "758AA5", "526F91", "8094AA"), "CCDEEC", "F0F7FA"),
}


def _ring(x, y, z, w, d, cut, dx=0):
    a, b = w / 2, d / 2
    c = min(cut, a / 3, b / 3)
    return [
        (x + dx + u, y + v, z)
        for u, v in (
            (-a + c, -b),
            (a - c, -b),
            (a, -b + c),
            (a, b - c),
            (a - c, b),
            (-a + c, b),
            (-a, b - c),
            (-a, -b + c),
        )
    ]


def _block(name, x, y, bottom, w, d, h, color, top=None, shear=0, bevel=0.08):
    # The main faces stay flat across their full span. A true narrow top bevel
    # and four clipped corners catch the light without rounding the silhouette.
    b = min(bevel, h * 0.16, w * 0.08, d * 0.08)
    rings = [
        _ring(x, y, bottom, w, d, b),
        _ring(x, y, bottom + h - b, w, d, b, shear),
        _ring(x, y, bottom + h, w - 2 * b, d - 2 * b, b, shear),
    ]
    return _loft(name, rings, [(color,), (top or color,)], top=top or color)


def _battlement(kind):
    tones, edge, cap = PAINT[kind]
    # Each tuple is a whole rectangular rock mass. Overlap the footprints so
    # that a slight turn of the camera reveals solid returns at every step.
    shapes = {
        "Yard": (
            (-10.35, 1.3, 11.3, 11.4, 28),
            (0.55, 2.45, 10.9, 9.1, 32),
            (10.15, 2.05, 11.7, 9.9, 22.1),
            (-8.7, -4.0, 14.6, 6, 12.4),
            (11.45, -3.65, 9.1, 6.4, 7.5),
        ),
        "Grove": (
            (-9.35, 1.8, 13.3, 10.4, 25.6),
            (1.2, 2.65, 10.7, 8.7, 19.7),
            (10.1, 1.55, 11.8, 10.9, 32),
            (-10.35, -4.0, 11.3, 6, 11.7),
            (3.6, -3.3, 15.1, 7.3, 7.6),
        ),
        "Mesa": (
            (-10.75, 2.1, 10.5, 9.8, 32),
            (0.0, 1.70, 13.2, 10.6, 23.4),
            (10.4, 2.55, 11.2, 8.9, 28.1),
            (-5.0, -3.5, 18.4, 7, 10.1),
            (12.4, -4.0, 7.2, 6, 13.3),
        ),
        "Ice": (
            (-9.4, 1.6, 13.2, 10.8, 25.6),
            (1.5, 2.35, 10.5, 9.3, 32),
            (10.5, 1.65, 11, 10.7, 22.2),
            (-9.5, -3.95, 13, 6.1, 12.9),
            (4.8, -3.4, 12.6, 7.2, 8.8),
        ),
    }[kind]
    names = ("West cut", "Deep central wall", "East fracture", "Near terrace", "Rock toe")
    for i, (x, y, w, d, h) in enumerate(shapes):
        thickness = (
            (0.73, 0.92, 0.61, 0.72, 0.58)
            if kind == "Ice"
            else (0.32, 0.4, 0.32, 0.38, 0.3)
            if kind == "Mesa"
            else (0.42, 0.46, 0.43, 0.40, 0.36)
        )[i]
        _block(names[i], x, y, 0, w, d, h - thickness, tones[i % 4], bevel=0.095)
        _block(names[i] + " cap", x, y, h - thickness, w, d, thickness, edge, cap, bevel=0.065)
    if kind == "Ice":
        # Uneven cut *square* ends distinguish a snow cornice from a grass lip.
        for index, width, shift, drop in ((0, 4.3, -2.3, 1.4), (2, 3.1, 1.8, 1.8), (3, 3.3, 2.6, 0.95)):
            x, y, w, d, h = shapes[index]
            _block(
                "Boxed snow overhang",
                x + shift,
                y - d / 2,
                h - drop - 0.2,
                width,
                0.22,
                drop,
                edge,
                cap,
                bevel=0.04,
            )
    elif kind == "Mesa":
        for index, fraction in ((0, 0.66), (2, 0.49), (4, 0.46)):
            x, y, w, d, h = shapes[index]
            _block(
                "Sandstone bed",
                x,
                y,
                h * fraction,
                w + 0.07,
                d + 0.08,
                0.48,
                "D89964",
                "EAB27B",
                bevel=0.04,
            )


def _broadleaf():
    _block("Square trunk", 0, 0, 0, 2.65, 2.6, 10.4, "885D42", shear=0.14)
    _block("West branch", -1.65, 0.36, 6.1, 3.35, 1.29, 1.35, "916443", shear=-0.56)
    _block("East branch", 1.50, -0.44, 7.48, 3.16, 1.32, 1.50, "936444", shear=0.68)
    # Five square masses form a wide skirt and two stepped crown levels. The
    # front projection keeps trunk and ground shadow visible from the entrance.
    canopy = (
        (-3.08, 0.93, 8.0, 8.54, 9.8, 4.15, "3B9F50", "54B857"),
        (3.65, -0.92, 9.06, 7.62, 9.17, 4.2, "48AE55", "60C25B"),
        (-0.18, 0.22, 11.36, 11.33, 10.82, 3.04, "51B653", "72CC60"),
        (-0.96, 0.72, 13.96, 8.22, 8.67, 3.04, "65C753", "84D960"),
        (5.95, 1.32, 10.10, 3.1, 7.0, 2.37, "48A84D", "60BD53"),
    )
    for x, y, z, w, d, h, side, top in canopy:
        _block("Segmented leaf crown", x, y, z, w, d, h, side, top, bevel=0.09)


def _fir():
    _block("Square spruce trunk", 0, 0, 0, 2.22, 2.30, 9.4, "805C48")
    for j, (x, y, z, w, d, h, cap) in enumerate(
        (
            (0, 0, 3.45, 12.0, 12.0, 4.46, 0.64),
            (0.16, 0.18, 7.73, 9.35, 9.12, 3.78, 0.57),
            (-0.05, 0.24, 11.31, 6.65, 6.64, 3.31, 0.55),
            (0.16, 0.18, 14.46, 4.20, 4.10, 3.54, 0.49),
        )
    ):
        _block(
            f"Evergreen tier {j + 1}",
            x,
            y,
            z,
            w,
            d,
            h - cap,
            ("2E836D", "3A8F70", "429B76", "4FA779")[j],
            bevel=0.08,
        )
        _block(f"Snow tier {j + 1}", x, y, z + h - cap, w, d, cap, "D4E9ED", "F1F8F5", bevel=0.07)


def _palm():
    for j, (x, z, w, h, lean) in enumerate(
        (
            (0, 0, 1.52, 4.6, 0.42),
            (0.42, 4.45, 1.37, 4.18, 0.58),
            (1.0, 8.48, 1.25, 4.67, 1.18),
            (2.18, 13, 1.23, 1.05, 0.12),
        )
    ):
        _block(
            "Segmented palm stem",
            x,
            0,
            z,
            w,
            w,
            h,
            ("9B7554", "A37A55", "A98059", "92A656")[j],
            shear=lean,
            bevel=0.07,
        )
    for j, deg in enumerate((4, 50, 105, 155, 212, 261, 315)):
        a = math.radians(deg)
        u, v = math.cos(a), math.sin(a)
        rings = []
        for distance, width, z in (
            (0, 0.40, 14.05),
            (2.8, 1.75, 15.12 + (j % 2) * 0.50),
            (5.4, 1.53, 14.4),
            (7.30 + (j % 3) * 0.21, 0.73, 12.18 + (j % 2) * 0.54),
        ):
            x, y = 2.26 + u * distance, v * distance
            # Rectangular leaf sections, with two clean bends from tip to stem.
            rings.append(
                [
                    (x - v * s * width / 2, y + u * s * width / 2, z + h)
                    for s, h in ((1, -0.16), (1, 0.15), (-1, 0.15), (-1, -0.16))
                ]
            )
        col = ("56B85D", "76C95F", "44AC64")[j % 3]
        _loft("Segmented palm leaf", rings, [(col,), (col,), (col,)], top=col)


def build_assets(kit):
    for name, painter in (
        ("YardBattlement", lambda: _battlement("Yard")),
        ("GroveBattlement", lambda: _battlement("Grove")),
        ("MesaBattlement", lambda: _battlement("Mesa")),
        ("IceBattlement", lambda: _battlement("Ice")),
        ("BlockBroadleaf", _broadleaf),
        ("BlockFir", _fir),
        ("BlockPalm", _palm),
    ):
        kit.begin(name)
        painter()
        kit.finish()
