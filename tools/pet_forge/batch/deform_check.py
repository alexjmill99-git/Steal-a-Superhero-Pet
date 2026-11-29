"""Extreme-pose deformation check for any game-named skinned rig (batch pipeline S4/S5).

blender -b --python-exit-code 2 -P tools/pet_forge/batch/deform_check.py -- <rig.glb> <topology> <out.json> [blender_front=-Y] [studs_per_unit=1]

Poses each of the body plan's "extremes" (degrees [pitch, yaw, roll] in the game frame,
L-authored, R mirrored; applied as CFrame.Angles, i.e. X*Y*Z, about each bone's head,
parents first) and measures against the rest pose:
  stretch: per-edge length ratio (max, p99, share of edges beyond +-50%)
  flipped: triangles whose normal turns more than 120 degrees (collapse or fold-through)
  rest_error_studs: evaluated rest vs bind positions
Works for the Tripo-rig conversion and the hand-rig baseline alike.
"""
import bpy, sys, json, math
from pathlib import Path
import numpy as np
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
src, topo, out = a[0], a[1], a[2]
front = a[3] if len(a) > 3 else "-Y"
spu = float(a[4]) if len(a) > 4 else 1.0
T = json.loads((Path(__file__).resolve().parent / "bodyplans" / f"{topo}.json").read_text())
AX = {"-Y": [[-1, 0, 0], [0, 0, 1], [0, 1, 0]], "+Y": [[1, 0, 0], [0, 0, 1], [0, -1, 0]],
      "+X": [[0, -1, 0], [0, 0, 1], [-1, 0, 0]], "-X": [[0, 1, 0], [0, 0, 1], [1, 0, 0]]}
G = Matrix(AX[front]); Gi = G.inverted()

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
mesh = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.vertex_groups)
me = mesh.data
edges = np.array([e.vertices[:] for e in me.edges])
me.calc_loop_triangles()
tris = np.array([t.vertices[:] for t in me.loop_triangles])


def evaluated():
    bpy.context.view_layer.update()
    ev = mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
    return np.array([ev.matrix_world @ v.co for v in ev.data.vertices])


bind = np.array([mesh.matrix_world @ v.co for v in me.vertices])
rest = evaluated()


def normals(p):
    n = np.cross(p[tris[:, 1]] - p[tris[:, 0]], p[tris[:, 2]] - p[tris[:, 0]])
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


L0 = np.linalg.norm(rest[edges[:, 0]] - rest[edges[:, 1]], axis=1)
N0 = normals(rest)


def game_rot(deg, mirror):
    p, y, r = (math.radians(v) for v in deg)
    if mirror: y, r = -y, -r
    R = Matrix.Rotation(p, 3, "X") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(r, 3, "Z")  # CFrame.Angles
    return (Gi @ R @ G).to_4x4()  # game-frame rotation expressed in Blender axes


def expand(pose):
    outp = {}
    for k, v in pose.items():
        if "{S}" in k:
            for s in "LR": outp[k.replace("{S}", s)] = (v, s == "R")
        else:
            outp[k] = (v, k.endswith("R") and k[:-1] + "L" in [b.name for b in arm.data.bones])
    return outp


def depth(b):
    d = 0
    while b.parent: b, d = b.parent, d + 1
    return d


results = {"rig": src, "topology": topo, "rest_error_studs": float(np.linalg.norm(rest - bind, axis=1).max() * spu), "poses": []}
pbs = sorted(arm.pose.bones, key=lambda pb: depth(pb.bone))
for ex in T["extremes"]:
    for pb in arm.pose.bones: pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    pose = expand(ex["pose"])
    missing = [k for k in pose if k not in arm.pose.bones]
    for pb in pbs:
        if pb.name not in pose: continue
        deg, mirror = pose[pb.name]
        h = arm.matrix_world.inverted() @ (arm.matrix_world @ pb.bone.head_local)
        cur = pb.matrix.copy()
        pivot = cur.to_translation()
        pb.matrix = Matrix.Translation(pivot) @ game_rot(deg, mirror) @ Matrix.Translation(-pivot) @ cur
        bpy.context.view_layer.update()
    p = evaluated()
    ratio = np.linalg.norm(p[edges[:, 0]] - p[edges[:, 1]], axis=1) / np.maximum(L0, 1e-9)
    flip = int((np.einsum("ij,ij->i", normals(p), N0) < -0.5).sum())
    results["poses"].append({"name": ex["name"], "missing_bones": missing,
                             "stretch_max": round(float(ratio.max()), 3), "compress_min": round(float(ratio.min()), 3),
                             "stretch_p99": round(float(np.percentile(ratio, 99)), 3),
                             "edges_beyond_50pct": round(float(((ratio > 1.5) | (ratio < 0.5)).mean() * 100), 3),
                             "flipped_tris": flip, "tris": int(len(tris))})
Path(out).write_text(json.dumps(results, indent=1))
print("DEFORM", Path(src).name, "rest_err", round(results["rest_error_studs"], 8))
for r in results["poses"]:
    print(f'  {r["name"]:<30} max {r["stretch_max"]:<6} min {r["compress_min"]:<6} p99 {r["stretch_p99"]:<6} >50% {r["edges_beyond_50pct"]}%  flipped {r["flipped_tris"]}/{r["tris"]} missing {r["missing_bones"]}')
