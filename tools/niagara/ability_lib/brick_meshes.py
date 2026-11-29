"""Write the studded brick, slab and rubble meshes the Impact library's mesh particles use, as OBJ files.

Plain Python (no Unreal). Units are Unreal centimetres: one Roblox stud is drawn as 20 uu so a 2x1 brick is
40 x 20 x 12 with two studs on top, matching the game's brick look (law 9). The bake imports these into
/Game/AbilityLib/Impact/Meshes/ before it authors the systems.

    python tools/niagara/ability_lib/brick_meshes.py <out dir>
"""

import math
import sys
from pathlib import Path


def box(verts, faces, x0, x1, y0, y1, z0, z1):
    base = len(verts)
    for z in (z0, z1):
        for y in (y0, y1):
            for x in (x0, x1):
                verts.append((x, y, z))
    # vertex index: x + 2y + 4z (each 0/1)
    quads = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
    for q in quads:
        faces.append(tuple(base + i for i in q))


def cylinder(verts, faces, cx, cy, z0, z1, radius, sides=10):
    base = len(verts)
    for z in (z0, z1):
        for i in range(sides):
            a = 2 * math.pi * i / sides
            verts.append((cx + radius * math.cos(a), cy + radius * math.sin(a), z))
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((base + i, base + j, base + sides + j, base + sides + i))
    faces.append(tuple(base + sides + i for i in range(sides)))
    faces.append(tuple(base + i for i in reversed(range(sides))))


def rubble(verts, faces, seed):
    """An irregular chunk: a squashed icosahedron with per-vertex jitter."""
    t = (1 + 5 ** 0.5) / 2
    pts = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
           (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
    tri = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
           (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10),
           (8, 6, 7), (9, 8, 1)]
    base = len(verts)
    for i, (x, y, z) in enumerate(pts):
        j = 0.78 + 0.34 * (math.sin(seed * 12.9898 + i * 78.233) * 43758.5453 % 1.0)
        verts.append((x * 9 * j, y * 7 * j, z * 6 * j))
    for a, b, c in tri:
        faces.append((base + a, base + b, base + c))


def write_obj(path, verts, faces):
    # One planar UV per vertex: the Interchange OBJ translator requires a UV index on every face corner.
    lines = [f"v {x:.4f} {y:.4f} {z:.4f}" for x, y, z in verts]
    lines += [f"vt {(x + y) / 100.0 + 0.5:.4f} {z / 100.0 + 0.5:.4f}" for x, y, z in verts]
    lines += ["f " + " ".join(f"{i + 1}/{i + 1}" for i in face) for face in faces]
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main(out):
    out.mkdir(parents=True, exist_ok=True)
    v, f = [], []
    box(v, f, -20, 20, -10, 10, -6, 6)
    cylinder(v, f, -10, 0, 6, 10, 6)
    cylinder(v, f, 10, 0, 6, 10, 6)
    write_obj(out / "SM_StudBrick.obj", v, f)
    v, f = [], []
    box(v, f, -40, 40, -20, 20, -4, 4)
    for sx in (-30, -10, 10, 30):
        for sy in (-10, 10):
            cylinder(v, f, sx, sy, 4, 8, 6)
    write_obj(out / "SM_StudSlab.obj", v, f)
    v, f = [], []
    rubble(v, f, 3.0)
    write_obj(out / "SM_Rubble.obj", v, f)
    print("wrote", sorted(p.name for p in out.glob("*.obj")))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
