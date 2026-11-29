"""Dump a rigged model's skeleton in the game frame (studs-free, fractions of the bounds).

blender -b -P tools/pet_forge/batch/tripo_skeleton.py -- <rigged .glb|.fbx> <out.json> [blender_front=-Y]

Game frame: +Y up, rig faces -Z, X = the game's +X. Fractions: x in [-0.5, 0.5] of width,
y in [0, 1] of height (floor 0), z in [-0.5, 0.5] of length (front -0.5).
Per bone: parent, head/tail, children, weighted vertex count and weighted centroid.
"""
import bpy, sys, json
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[0], args[1]
front = args[2] if len(args) > 2 else "-Y"

# Blender -> game, for each supported Blender front axis (Blender is Z up).
AXES = {
    "-Y": lambda v: (-v[0], v[2], v[1]),
    "+Y": lambda v: (v[0], v[2], -v[1]),
    "+X": lambda v: (-v[1], v[2], -v[0]),
    "-X": lambda v: (v[1], v[2], v[0]),
}
to_game = AXES[front]

bpy.ops.wm.read_factory_settings(use_empty=True)
if src.lower().endswith(".fbx"):
    bpy.ops.import_scene.fbx(filepath=src)
else:
    bpy.ops.import_scene.gltf(filepath=src)
arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
# Skinned meshes only: the glTF importer adds an unskinned bone-shape Icosphere.
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and o.vertex_groups]
pts, owner = [], {}
for m in meshes:
    names = {g.index: g.name for g in m.vertex_groups}
    for v in m.data.vertices:
        p = np.array(to_game(m.matrix_world @ v.co))
        pts.append(p)
        if v.groups:
            g = max(v.groups, key=lambda g: g.weight)
            owner.setdefault(names[g.group], []).append(p)
pts = np.array(pts)
lo, hi = pts.min(0), pts.max(0)
size = hi - lo


def frac(p):
    p = np.asarray(p)
    return [round(float((p[0] - lo[0]) / size[0] - .5), 3), round(float((p[1] - lo[1]) / size[1]), 3),
            round(float((p[2] - lo[2]) / size[2] - .5), 3)]


bones = []
for b in arm.data.bones:
    h = to_game(arm.matrix_world @ b.head_local)
    t = to_game(arm.matrix_world @ b.tail_local)
    own = owner.get(b.name, [])
    bones.append({"name": b.name, "parent": b.parent.name if b.parent else "",
                  "children": [c.name for c in b.children], "head": frac(h), "tail": frac(t),
                  "verts": len(own), "centroid": frac(np.mean(own, 0)) if own else None})
json.dump({"source": src, "blender_front": front, "size": [round(float(s), 4) for s in size],
           "bones": bones}, open(out, "w"), indent=1)
print("SKELETON", len(bones), "bones, size", np.round(size, 3))
for b in bones:
    print(f'{b["name"]:<22} < {b["parent"]:<22} head {b["head"]} verts {b["verts"]}')
