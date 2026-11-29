"""Bake AvatarCasts.blend Actions into Roblox R15 joint transforms for make_rbxm.py.

  "$B" -b tools/avatar_cast/AvatarCasts.blend --python tools/avatar_cast/export_casts.py -- \
      --out tools/avatar_cast/build/casts.json

Every frame of every Cast_* Action is evaluated (leg IK included), each bone is mapped to its
Roblox part, and each joint's Transform is solved from Part1 = Part0 * C0 * Transform * C1^-1.
Waist_upper is the chest's rotation relative to HumanoidRootPart, used by the upper-body
variant, which leaves the pelvis and legs to the walk or run animation.
"""
import json
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
FPS = 60
M = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # Roblox -> Blender
MC = M.to_4x4()
MCI = MC.inverted()


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.join(HERE, "build", "casts.json")
    for i, a in enumerate(argv):
        if a == "--out":
            out = argv[i + 1]
    return out


def cframe(mat):
    t = mat.to_translation()
    r = mat.to_3x3().normalized()
    return [round(v, 6) for v in (t.x, t.y, t.z, r[0][0], r[0][1], r[0][2], r[1][0], r[1][1], r[1][2],
                                  r[2][0], r[2][1], r[2][2])]


def main():
    out = args()
    with open(os.path.join(HERE, "r15_rig.json")) as f:
        rig = json.load(f)
    parts, joints = rig["parts"], rig["joints"]
    scene = bpy.context.scene
    arm = bpy.data.objects["AvatarRig"]
    # Rest frames come from the joint chain (Part1 = Part0 * C0 * C1^-1), not the measured part
    # positions, which sit a few hundredths of a stud off their attachments on this rig. That keeps
    # every Transform exactly identity at rest.
    rest = {"HumanoidRootPart": Vector(parts["HumanoidRootPart"]["position"])}
    for j in joints:
        rest[j["part1"]] = rest[j["part0"]] + Vector(j["c0"]) - Vector(j["c1"])
    bone_to_part = {}
    for name in parts:
        rest_world = Matrix.Translation(M @ rest[name])
        bone_to_part[name] = arm.data.bones[name].matrix_local.inverted() @ rest_world
    result = {"fps": FPS, "joints": [[j["name"], j["part0"], j["part1"]] for j in joints], "clips": {}}
    for action in sorted((a for a in bpy.data.actions if a.name.startswith("Cast_")), key=lambda a: a.name):
        key = action.name[len("Cast_"):]
        arm.animation_data.action = action
        if hasattr(arm.animation_data, "action_suitable_slots") and arm.animation_data.action_slot is None:
            arm.animation_data.action_slot = arm.animation_data.action_suitable_slots[0]
        first, last = (int(round(v)) for v in action.frame_range)
        frames = []
        for frame in range(first, last + 1):
            scene.frame_set(frame)
            depsgraph = bpy.context.evaluated_depsgraph_get()
            evaluated = arm.evaluated_get(depsgraph)
            world = {}
            for name in parts:
                pose = evaluated.matrix_world @ evaluated.pose.bones[name].matrix @ bone_to_part[name]
                world[name] = MCI @ pose @ MC
            row = {}
            for j in joints:
                c0 = Matrix.Translation(Vector(j["c0"]))
                c1 = Matrix.Translation(Vector(j["c1"]))
                transform = c0.inverted() @ world[j["part0"]].inverted() @ world[j["part1"]] @ c1
                row[j["name"]] = cframe(transform)
            chest = (world["HumanoidRootPart"].inverted() @ world["UpperTorso"]).to_3x3().to_4x4()
            row["Waist_upper"] = cframe(chest)
            frames.append({"t": round((frame - first) / FPS, 6), "j": row})
        markers = {name: round((int(f) - first) / FPS, 6) for name, f in action["markers"].items()}
        result["clips"][key] = {
            "name": action.get("clip_name", key),
            "windup": float(action.get("windup", 0)),
            "markers": markers,
            "frames": frames,
        }
        print(key, len(frames), "frames", markers)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "w") as f:
        json.dump(result, f, separators=(",", ":"))
    print("wrote", out)


if __name__ == "__main__":
    main()
