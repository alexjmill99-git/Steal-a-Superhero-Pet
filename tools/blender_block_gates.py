"""Square masonry portals for World 1, with shared Studio placement dimensions.

Blender X spans the opening, Z is up and -Y faces arriving players. Each model
has a centered ground pivot. The finished meshes are placed at unit scale.
"""

from dataclasses import dataclass
from itertools import pairwise


@dataclass(frozen=True)
class Gate:
    mesh: str
    opening: float
    height: float
    stone: str
    shadow: str
    high: str
    cap: str
    register: str


GATES = {
    "Headquarters": Gate("BrickYardEntrance", 38, 41, "A3A6AC", "888E98", "BCC0C5", "92D850", "A2F46C"),
    "CalibrationYard": Gate(
        "BrickGroveGate", 28.8, 42, "959E93", "79847B", "B2BBAA", "83CA49", "A5F568"
    ),
    "RelayGrove": Gate("BrickBasinGate", 28.8, 46, "D2B17F", "AF8F66", "EACDA3", "E9C588", "E7F681"),
    "SunwellBasin": Gate("BrickRimeGate", 28.8, 49, "8399AF", "627C96", "A5BACA", "E6F2F4", "B1F7D9"),
    "RimeArray": Gate("BrickOverlookGate", 28.8, 53, "758BA4", "576E89", "99ACC0", "EDF5F8", "B5F2E3"),
}


def _brick(name, x, y, bottom, width, depth, height, color, top=None):
    # The same layout table is imported by the Roblox builder outside Blender.
    from blender_field_assets import _loft

    a, b = width / 2, depth / 2
    corners = ((x - a, y - b), (x + a, y - b), (x + a, y + b), (x - a, y + b))
    rings = [[(u, v, z) for u, v in corners] for z in (bottom, bottom + height)]
    _loft(name, rings, [(color,)], top=top or color)


def _pier(gate, side):
    half = gate.opening / 2
    center = side * (half + 4.5)
    _brick("Foundation bond", side * (half + 4.65), 0, 0, 9.3, 9.0, 2.3, gate.shadow, gate.high)
    _brick("Plinth course", center, 0, 2.3, 9, 8.5, 1.5, gate.high)
    top = gate.height - 10.5
    _brick("Recessed mortar", center, 0, 3.8, 8.52, 7.7, top - 3.8, gate.shadow)
    # Alternate single ashlar blocks and two-block courses above the plinth.
    # The recessed backing is visible only in the narrow physical joints.
    for i, (lo, hi) in enumerate(((0, 0.21), (0.21, 0.46), (0.46, 0.73), (0.73, 1))):
        bottom = 3.8 + lo * (top - 3.8)
        h = (hi - lo) * (top - 3.8) - 0.085
        splits = (0, 0.40 + 0.15 * (i % 3), 1) if i % 2 else (0, 1)
        for j, (a, b) in enumerate(pairwise(splits)):
            w = 8.86 * (b - a) - 0.06
            x = side * (half + 0.08 + 8.86 * (a + b) / 2)
            col = gate.high if i == 2 else gate.stone
            if len(splits) == 3 and j == 1 and i == 1:
                col = gate.shadow
            _brick("Jamb ashlar", x, 0, bottom, w, 8.04, h, col)
    _brick("Shoulder bed", side * (half + 5.1), 0, top, 10.2, 8.34, 1.05, gate.high)
    _brick("Corbel course", side * (half + 5.65), 0, top + 1.05, 11.3, 8.65, 1.45, gate.stone)
    for face in (-1, 1):
        for i, h in enumerate((6.5, 13.5, 20.5)):
            x = side * (half + (3.55 if i == 1 else 2.30))
            _brick("Square register socket", x, face * 4.075, h - 0.96, 1.92, 0.14, 1.92, gate.shadow)
            _brick(
                "Stepped register",
                x + side * 1.21,
                face * 4.082,
                h - 0.02,
                0.88,
                0.13,
                0.88,
                gate.register,
            )


def _build(gate):
    half = gate.opening / 2
    for side in (-1, 1):
        _pier(gate, side)
    bottom = gate.height - 8
    _brick("Recessed lintel soffit", 0, 0, bottom, 2 * (half + 10.2), 7.25, 1.12, gate.shadow)
    width = 2 * (half + 10.85)
    # A continuous core carries a coarse five-block bond across the doorway.
    _brick("Lintel mortar", 0, 0, bottom + 1.12, width - 0.19, 7.68, 5.98, gate.shadow)
    cuts = (0, 0.17, 0.36, 0.64, 0.83, 1)
    for i, (a, b) in enumerate(pairwise(cuts)):
        _brick(
            "Lintel ashlar",
            (a + b - 1) * width / 2,
            0,
            bottom + 1.12,
            (b - a) * width - 0.085,
            8.12,
            5.98,
            gate.high if i in (1, 3) else gate.stone,
        )
    _brick("Flat cap slab", 0, 0, gate.height - 0.90, 2 * (half + 11.4), 8.68, 0.90, gate.cap)
    mounting_width = 25.6 if gate.opening == 38 else 20
    for face in (-1, 1):
        _brick(
            "Sign mounting stone",
            0,
            face * 4.11,
            gate.height - 6.23,
            mounting_width,
            0.17,
            4.02,
            gate.shadow,
        )
        # Two square keys echo the pixel register and identify the door at range.
        for side in (-1, 1):
            _brick(
                "Lintel key",
                side * (half + 3.1),
                face * 4.105,
                gate.height - 4.7,
                1.72,
                0.12,
                1.72,
                gate.register,
            )


def build_assets(kit):
    for gate in GATES.values():
        kit.begin(gate.mesh)
        _build(gate)
        kit.finish()
