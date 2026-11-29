"""Convert the baked World 1 FBXs to local Studio preview assets with Blender.

blender -b --python-exit-code 1 --python tools/install_w1_preview.py -- --asset TrailRibbonStall
blender -b --python-exit-code 1 --python tools/install_w1_preview.py -- --install --family MarketPaint
blender -b --python-exit-code 1 --python tools/install_w1_preview.py -- --install --textures-only

An installation writes only data files in content/models/SuperheroPetsW1 in one
Studio version. Run again after a Studio version update to install for that build.

FileMesh format reference: https://devforum.roblox.com/t/326114
"""

import argparse
import hashlib
import json
import math
import re
import shutil
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
ART = Path(__file__).resolve().parents[1] / "world/art"
STAGE = Path("D:/Roblox/SuperheroPets/ref/w1-world-rebuild/local-content")
STUDIO_VERSIONS = Path.home() / "AppData/Local/Roblox/Versions"
FOLDER = "SuperheroPetsW1"
SKY = ("SkyHorizon", "SkyZenith", "SkyNadir")
FORMAT = b"version 2.00\n"
HEADER = struct.Struct("<HBBII")
VERTEX = struct.Struct("<8f4b")
FACE = struct.Struct("<3I")


def roblox_axes(point):
    # The FBX round trip retains export_world_art.py's half turn about Blender
    # Z. Converting its Blender X/Y/Z to Roblox X/Y/Z now preserves winding.
    return Vector((point.x, point.z, -point.y))


def unit_tangent(normal, tangent):
    projected = tangent - normal * tangent.dot(normal)
    if projected.length < 0.00001:
        helper = Vector((1, 0, 0)) if abs(normal.x) < 0.85 else Vector((0, 1, 0))
        projected = helper - normal * helper.dot(normal)
    return projected.normalized()


def studio_directory(selected):
    root = STUDIO_VERSIONS.resolve()
    if selected:
        candidates = [Path(selected).resolve()]
    else:
        candidates = sorted(
            (path for path in root.glob("version-*") if (path / "RobloxStudioBeta.exe").is_file()),
            key=lambda path: (path / "RobloxStudioBeta.exe").stat().st_mtime,
            reverse=True,
        )
    if not candidates:
        raise ValueError("No Roblox Studio version is installed in the current user's Roblox/Versions")
    version = candidates[0]
    if (
        version.parent != root
        or not re.fullmatch(r"version-[0-9A-Fa-f]+", version.name)
        or not (version / "RobloxStudioBeta.exe").is_file()
    ):
        raise ValueError(f"Expected a versioned Roblox Studio install beneath {root}, got {version}")
    target = (version / "content" / "models" / FOLDER).resolve()
    if target.parent != (version / "content" / "models") or target.name != FOLDER:
        raise ValueError(f"Unexpected or redirected Studio models directory: {target}")
    return target


def read_fbx(name, entry):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    source = ART / "meshes" / f"{name}.fbx"
    bpy.ops.import_scene.fbx(filepath=str(source), use_custom_normals=True, use_image_search=False)
    objects = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    if len(objects) != 1:
        raise ValueError(f"{source.name} contains {len(objects)} mesh objects, expected one baked mesh")
    obj = objects[0]
    geometry = obj.data
    uv_layer = geometry.uv_layers.active
    if not uv_layer:
        raise ValueError(f"{name} has no UVs for its paint atlas")
    matrix = obj.matrix_world
    vectors = matrix.to_3x3()
    normals = vectors.inverted().transposed()
    coords = [roblox_axes(matrix @ vertex.co) for vertex in geometry.vertices]
    low = Vector(min(point[i] for point in coords) for i in range(3))
    high = Vector(max(point[i] for point in coords) for i in range(3))
    extent, center = high - low, (high + low) / 2
    for actual, expected, label in (
        (extent, entry["size"], "size"),
        (center, entry["center"], "center"),
    ):
        if max(abs(a - b) for a, b in zip(actual, expected)) > 0.0025:
            raise ValueError(f"{name} {label} {tuple(actual)} differs from its catalog {expected}")
    geometry.calc_loop_triangles()
    geometry.calc_tangents(uvmap=uv_layer.name)
    reflected = vectors.determinant() < 0
    packed = {}
    triangles = []
    for tri in geometry.loop_triangles:
        indices = []
        for index in reversed(tri.loops) if reflected else tri.loops:
            loop = geometry.loops[index]
            position = coords[loop.vertex_index] - center
            normal = roblox_axes(normals @ geometry.corner_normals[index].vector).normalized()
            if normal.length < 0.9:
                normal = roblox_axes(normals @ tri.normal).normalized()
            tangent = unit_tangent(normal, roblox_axes(vectors @ loop.tangent))
            uv = uv_layer.uv[index].vector
            # Blender's UV origin is bottom left, while Roblox FileMesh uses a
            # top-left texture origin. A V flip reverses bitangent handedness.
            sign = (1 if reflected else -1) * (1 if loop.bitangent_sign >= 0 else -1)
            tbytes = tuple(max(-127, min(127, round(t * 127))) for t in tangent)
            vertex = VERTEX.pack(*position, *normal, uv.x, 1 - uv.y, *tbytes, sign * 127)
            if vertex not in packed:
                packed[vertex] = len(packed)
            indices.append(packed[vertex])
        triangles.append(FACE.pack(*indices))
    if len(triangles) != entry["triangles"]:
        raise ValueError(f"{name} round-trip triangle count differs from its catalog")
    data = b"".join(
        (
            FORMAT,
            HEADER.pack(HEADER.size, VERTEX.size, FACE.size, len(packed), len(triangles)),
            b"".join(packed),
            b"".join(triangles),
        )
    )
    return data, tuple(extent)


def verify_mesh(data, expected):
    """Independently read the FileMesh container and check its geometry contract."""
    if not data.startswith(FORMAT):
        raise ValueError("Lost FileMesh version line")
    h, v, f, nverts, nfaces = HEADER.unpack_from(data, len(FORMAT))
    start = len(FORMAT) + h
    end = start + nverts * v
    if (
        (h, v, f) != (12, 36, 12)
        or not nverts
        or nfaces != expected["triangles"]
        or end + nfaces * f != len(data)
    ):
        raise ValueError("FileMesh binary dimensions are inconsistent")
    minima = [math.inf] * 3
    maxima = [-math.inf] * 3
    for record in VERTEX.iter_unpack(memoryview(data)[start:end]):
        if not all(math.isfinite(x) for x in record[:8]) or not all(
            -0.001 <= t <= 1.001 for t in record[6:8]
        ):
            raise ValueError("Nonfinite geometry or invalid atlas sample")
        if (
            not 0.94 <= math.hypot(*record[3:6]) <= 1.06
            or not 0.97 <= math.hypot(*record[8:11]) / 127 <= 1.03
        ):
            raise ValueError("Invalid normal or tangent")
        for i in range(3):
            minima[i] = min(minima[i], record[i])
            maxima[i] = max(maxima[i], record[i])
    for i, dim in enumerate(expected["size"]):
        if abs(minima[i] + dim / 2) > 0.003 or abs(maxima[i] - dim / 2) > 0.003:
            raise ValueError("Saved mesh is not centered on its catalog bounds")
    if any(max(tri) >= nverts for tri in FACE.iter_unpack(memoryview(data)[end:])):
        raise ValueError("FileMesh triangle references a missing vertex")
    return nverts, nfaces


def copy_checked(source, destination):
    if destination.resolve().parent != destination.parent.resolve() or destination.is_symlink():
        raise ValueError(f"Refusing redirected output file {destination}")
    if (
        destination.is_file()
        and hashlib.sha256(source.read_bytes()).digest()
        == hashlib.sha256(destination.read_bytes()).digest()
    ):
        return
    shutil.copyfile(source, destination)
    if hashlib.sha256(source.read_bytes()).digest() != hashlib.sha256(destination.read_bytes()).digest():
        raise OSError(f"Incomplete copy of {source.name}")


def main(args):
    catalog = json.loads((ART / "catalog.json").read_text())
    families = {entry["atlas"] for entry in catalog.values()}
    available = {p.stem for p in (ART / "textures").glob("*.png")}
    for name in set(catalog) | available | set(args.asset) | set(args.texture) | set(args.family):
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9]*", name):
            raise ValueError(f"Invalid asset name {name!r}")
    if set(args.asset) - set(catalog) or set(args.family) - (families | {"SkyPaint"}):
        raise ValueError("Requested asset or family is absent from the export catalog")
    selected = {k for k, v in catalog.items() if v["atlas"] in args.family} | set(args.asset)
    texture_names = set(args.texture)
    if not any((args.asset, args.family, args.texture)):
        selected = set(catalog)
        texture_names = available | families
    else:
        texture_names.update(catalog[n]["atlas"] for n in selected)
        if "SkyPaint" in args.family:
            texture_names.update(SKY)
    if args.textures_only:
        selected.clear()
    if texture_names - available:
        raise ValueError(f"Missing atlas or sky texture: {sorted(texture_names - available)}")
    target = studio_directory(args.studio_version) if args.install else None
    STAGE.mkdir(parents=True, exist_ok=True)
    paths = []
    for name in sorted(selected):
        payload, extent = read_fbx(name, catalog[name])
        path = STAGE / f"{name}.mesh"
        path.write_bytes(payload)
        v, f = verify_mesh(path.read_bytes(), catalog[name])
        paths.append(path)
        print(f"{name}: {v} vertices, {f} triangles, X/Y/Z {tuple(round(c, 3) for c in extent)} studs")
    for name in sorted(texture_names):
        source = ART / "textures" / f"{name}.png"
        if not source.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
            raise ValueError(f"Invalid PNG: {source}")
        target_file = STAGE / source.name
        copy_checked(source, target_file)
        paths.append(target_file)
    if target:
        target.mkdir(exist_ok=True)
        for source in paths:
            copy_checked(source, target / source.name)
    print(
        f"{'Installed' if target else 'Staged'} {len(selected)} meshes and {len(texture_names)} PNGs in {target or STAGE}"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--asset", action="append", default=[], help="include one model, repeatable")
    parser.add_argument(
        "--family", action="append", default=[], help="include one mesh/sky family, repeatable"
    )
    parser.add_argument(
        "--texture", action="append", default=[], help="include a PNG by name, repeatable"
    )
    parser.add_argument(
        "--textures-only", action="store_true", help="install atlas/sky textures without meshes"
    )
    parser.add_argument(
        "--install", action="store_true", help="copy verified data to the local Studio version"
    )
    parser.add_argument(
        "--studio-version",
        help="explicit Studio version directory under the current user’s Roblox/Versions",
    )
    main(parser.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []))
