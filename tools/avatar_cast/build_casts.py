"""Build AvatarCasts.blend: an R15 armature matching the game avatar plus one cast Action per key.

  "$B" -b --factory-startup --python tools/avatar_cast/build_casts.py -- \
      --out tools/avatar_cast/AvatarCasts.blend [--render D:/Roblox/SuperheroPets/avatar-cast-review]

Bones carry the Roblox part names, so export_casts.py maps each one straight onto its R15 joint.
The legs are IK-driven from IK_Foot.R / IK_Foot.L controllers (poles IK_Knee.*), so the feet stay
planted while the pelvis drops, twists or lunges; the export bakes the evaluated pose.
Seeds come from cast_clips.py; once built, the .blend is the source to edit.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import cast_clips  # noqa: E402

FPS = 60
M = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # Roblox axes -> Blender axes (Y up -> Z up)

# Pose key -> bone. Root moves the pelvis (LowerTorso) relative to HumanoidRootPart.
CHANNEL_BONE = {
    "Root": "LowerTorso", "Waist": "UpperTorso", "Neck": "Head",
    "RShoulder": "RightUpperArm", "RElbow": "RightLowerArm", "RWrist": "RightHand",
    "LShoulder": "LeftUpperArm", "LElbow": "LeftLowerArm", "LWrist": "LeftHand",
    "FootR": "IK_Foot.R", "FootL": "IK_Foot.L",
}
# Successive breaking of joints: frames each bone's keys move relative to the hand (pelvis leads,
# chest follows, the wrist and head trail a frame). Applied to every key after a segment's start.
LEAD_FRAMES = {
    "LowerTorso": -2, "UpperTorso": -1, "Head": 1,
    "RightUpperArm": -1, "RightLowerArm": 0, "RightHand": 1,
    "LeftUpperArm": -1, "LeftLowerArm": 0, "LeftHand": 1,
    "IK_Foot.R": -2, "IK_Foot.L": -2,
}
COLORS = {"Right": (0.92, 0.47, 0.31, 1), "Left": (0.35, 0.59, 0.92, 1),
          "Head": (0.98, 0.86, 0.67, 1), "Body": (0.93, 0.93, 0.93, 1)}


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"out": os.path.join(HERE, "AvatarCasts.blend"), "render": None}
    for i, a in enumerate(argv):
        if a in ("--out", "--render"):
            out[a[2:]] = argv[i + 1]
    return out


def r2b(v):
    return M @ Vector(v)


def rot_r2b(r):
    return M @ r @ M.transposed()


def roblox_euler(pitch, yaw, roll):
    """CFrame.fromEulerAnglesYXZ in Roblox axes: yaw * pitch * roll."""
    rx = Matrix.Rotation(math.radians(pitch), 3, "X")
    ry = Matrix.Rotation(math.radians(yaw), 3, "Y")
    rz = Matrix.Rotation(math.radians(roll), 3, "Z")
    return ry @ rx @ rz


def load_rig():
    with open(os.path.join(HERE, "r15_rig.json")) as f:
        rig = json.load(f)
    parts = rig["parts"]
    # Rest positions follow the joint chain (Part1 = Part0 * C0 * C1^-1) so each bone pivots exactly
    # where the R15 joint does; the measured part positions sit a few hundredths of a stud off.
    rest = {"HumanoidRootPart": Vector(parts["HumanoidRootPart"]["position"])}
    pivots = {}
    for j in rig["joints"]:
        pivots[j["part1"]] = rest[j["part0"]] + Vector(j["c0"])
        rest[j["part1"]] = pivots[j["part1"]] - Vector(j["c1"])
    for name, position in rest.items():
        parts[name] = dict(parts[name], position=list(position))
    return rig, parts, pivots


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    return scene


def build_armature(parts, pivots):
    arm_data = bpy.data.armatures.new("AvatarRig")
    arm = bpy.data.objects.new("AvatarRig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    up, down, fwd = (0, 1, 0), (0, -1, 0), (0, 0, -1)  # Roblox directions
    ground = parts["RightFoot"]["position"][1] - parts["RightFoot"]["size"][1] / 2

    def add(name, head, tail, parent=None, connect=False, roll_z=None, deform=True):
        b = eb.new(name)
        b.head, b.tail = r2b(head), r2b(tail)
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        b.align_roll(Vector(roll_z))
        b.use_deform = deform
        return b

    # Roll keeps every bone's local X on the avatar's +X (Blender roll targets for Z).
    ROLL_UP, ROLL_DOWN, ROLL_FWD = (0, -1, 0), (0, 1, 0), (0, 0, 1)
    add("HumanoidRootPart", (0, ground, 0), (0, ground + 0.6, 0), roll_z=ROLL_UP)
    add("LowerTorso", pivots["LowerTorso"], pivots["UpperTorso"], "HumanoidRootPart", roll_z=ROLL_UP)
    add("UpperTorso", pivots["UpperTorso"], pivots["Head"], "LowerTorso", True, ROLL_UP)
    add("Head", pivots["Head"], pivots["Head"] + Vector((0, 1.15, 0)), "UpperTorso", True, ROLL_UP)
    for side in ("Right", "Left"):
        add(side + "UpperArm", pivots[side + "UpperArm"], pivots[side + "LowerArm"], "UpperTorso", roll_z=ROLL_DOWN)
        add(side + "LowerArm", pivots[side + "LowerArm"], pivots[side + "Hand"], side + "UpperArm", True, ROLL_DOWN)
        add(side + "Hand", pivots[side + "Hand"], pivots[side + "Hand"] + Vector((0, -0.32, 0)), side + "LowerArm", True, ROLL_DOWN)
        # A perfectly straight leg leaves Blender's IK solver no bend direction, so the knee sits
        # 0.03 studs forward of the R15 pivot (a ~0.03 stud slide at full flex after baking).
        knee = pivots[side + "LowerLeg"] + Vector((0, 0, -0.03))
        add(side + "UpperLeg", pivots[side + "UpperLeg"], knee, "LowerTorso", roll_z=ROLL_DOWN)
        add(side + "LowerLeg", knee, pivots[side + "Foot"], side + "UpperLeg", True, ROLL_DOWN)
        add(side + "Foot", pivots[side + "Foot"], pivots[side + "Foot"] + Vector((0, 0, -0.5)), side + "LowerLeg", True, ROLL_FWD)
        tag = side[0]
        add("IK_Foot." + tag, pivots[side + "Foot"], pivots[side + "Foot"] + Vector((0, 0, -0.6)),
            "HumanoidRootPart", roll_z=ROLL_FWD, deform=False)
        knee = pivots[side + "LowerLeg"] + Vector((0, 0, -3))
        add("IK_Knee." + tag, knee, knee + Vector((0, 0.3, 0)), "HumanoidRootPart", roll_z=ROLL_UP, deform=False)
    bpy.ops.object.mode_set(mode="POSE")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    arm_data.display_type = "STICK"
    arm.show_in_front = True
    return arm, ground


def build_meshes(arm, parts):
    mats = {}
    for key, color in COLORS.items():
        m = bpy.data.materials.new("Avatar" + key)
        m.diffuse_color = color
        mats[key] = m
    bpy.ops.object.mode_set(mode="OBJECT")
    for name, part in parts.items():
        if name == "HumanoidRootPart":
            continue
        bpy.ops.mesh.primitive_cube_add(size=1)
        obj = bpy.context.active_object
        obj.name = "Mesh_" + name
        obj.data.materials.append(mats["Right" if "Right" in name else "Left" if "Left" in name
                                        else "Head" if name == "Head" else "Body"])
        world = Matrix.Translation(r2b(part["position"])) @ Matrix.Diagonal(
            Vector((part["size"][0], part["size"][2], part["size"][1], 1)))
        obj.parent = arm
        obj.parent_type = "BONE"
        obj.parent_bone = name
        bpy.context.view_layer.update()
        obj.matrix_world = world
        # Bevel for readable silhouettes in review renders.
        bev = obj.modifiers.new("Bevel", "BEVEL")
        bev.width, bev.segments = 0.04, 2
        bev.affect = "EDGES"


def build_floor(ground):
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, r2b((0, ground, 0)).z))
    floor = bpy.context.active_object
    floor.name = "Floor"
    m = bpy.data.materials.new("Floor")
    m.diffuse_color = (0.55, 0.56, 0.6, 1)
    floor.data.materials.append(m)


def setup_ik(arm):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    for side in ("Right", "Left"):
        tag = side[0]
        ik = arm.pose.bones[side + "LowerLeg"].constraints.new("IK")
        ik.target, ik.subtarget = arm, "IK_Foot." + tag
        ik.pole_target, ik.pole_subtarget = arm, "IK_Knee." + tag
        ik.chain_count = 2
        ik.use_tail = True
        cr = arm.pose.bones[side + "Foot"].constraints.new("COPY_ROTATION")
        cr.target, cr.subtarget = arm, "IK_Foot." + tag
    # Pick the pole angle that bends the knees forward under a test crouch.
    lower = arm.pose.bones["LowerTorso"]
    rest = lower.bone.matrix_local.to_3x3()
    lower.location = rest.inverted() @ r2b((0, -0.45, 0))
    best = None
    for angle in (-90, 90, 0, 180):
        for side in ("Right", "Left"):
            arm.pose.bones[side + "LowerLeg"].constraints["IK"].pole_angle = math.radians(angle)
        bpy.context.view_layer.update()
        knee = arm.pose.bones["RightLowerLeg"].head
        rest_knee = arm.pose.bones["RightLowerLeg"].bone.head_local
        score = knee.y - rest_knee.y - 3 * abs(knee.x - rest_knee.x)  # Blender +Y is the avatar's front
        if best is None or score > best[0]:
            best = (score, angle)
    for side in ("Right", "Left"):
        arm.pose.bones[side + "LowerLeg"].constraints["IK"].pole_angle = math.radians(best[1])
    bpy.context.view_layer.update()
    tail = arm.pose.bones["RightLowerLeg"].tail
    target = arm.pose.bones["IK_Foot.R"].head
    lower.location = (0, 0, 0)
    bpy.context.view_layer.update()
    print("IK pole angle", best[1], "ankle error", round((tail - target).length, 4))
    return best[1]


def channelbag_fcurves(arm, action):
    try:
        from bpy_extras import anim_utils
        bag = anim_utils.action_get_channelbag_for_slot(action, arm.animation_data.action_slot)
        if bag is not None:
            return bag.fcurves
    except (ImportError, AttributeError):
        pass
    return action.fcurves


def pose_values(arm, bone, channel, values, toe):
    """Bone-local quaternion and location for one Roblox-space pose entry."""
    pb = arm.pose.bones[bone]
    rest = pb.bone.matrix_local.to_3x3()
    loc = Vector((0, 0, 0))
    if channel in ("FootR", "FootL"):
        x, y, z, heel = values if values else (0, 0, 0, 0)
        h = math.radians(heel)
        offset = (x, y + toe * math.sin(h), z + toe * (1 - math.cos(h)))
        rot = Matrix.Rotation(-h, 3, "X")
        loc = rest.inverted() @ r2b(offset)
    else:
        v = values if values else (0, 0, 0)
        rot = roblox_euler(v[0], v[1], v[2])
        if channel == "Root" and len(v) >= 6:
            loc = rest.inverted() @ r2b((v[3], v[4], v[5]))
    quat = (rest.inverted() @ rot_r2b(rot) @ rest).to_quaternion()
    return quat, loc


def build_action(arm, key, clip, parts):
    action = bpy.data.actions.new("Cast_" + key)
    action.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = action
    windup = clip["windup"]
    toe = parts["RightFoot"]["size"][2] * 0.55
    channels = list(CHANNEL_BONE)
    markers = {}
    flats = {CHANNEL_BONE[c]: set() for c in channels}
    segment_start = 0
    for seg_name, keys in clip["segments"]:
        prefix = seg_name
        markers[prefix or "Start"] = segment_start
        times = [segment_start]
        for k in keys:
            t = k["u"] * windup if "u" in k else windup + k["a"]
            times.append(segment_start + round(t * FPS))
        markers[prefix + "Release"] = segment_start + round(windup * FPS)
        for i, k in enumerate(keys):
            if k.get("end"):
                markers[prefix + "End"] = times[i + 1]
        markers[prefix + "Stop"] = times[-1]
        poses = [dict()] + [k["pose"] for k in keys]
        flat_keys = [True] + [bool(k.get("flat")) for k in keys]
        for channel in channels:
            bone = CHANNEL_BONE[channel]
            pb = arm.pose.bones[bone]
            lead = LEAD_FRAMES.get(bone, 0)
            prev_frame, prev_quat = None, None
            for i, (frame, pose) in enumerate(zip(times, poses)):
                if i > 0 and i < len(times) - 1:
                    frame = frame + lead
                if prev_frame is not None:
                    frame = max(frame, prev_frame + 1)
                quat, loc = pose_values(arm, bone, channel, pose.get(channel), toe)
                if prev_quat is not None and prev_quat.dot(quat) < 0:
                    quat.negate()
                pb.rotation_quaternion = quat
                pb.keyframe_insert("rotation_quaternion", frame=frame, group=bone)
                if channel in ("Root", "FootR", "FootL"):
                    pb.location = loc
                    pb.keyframe_insert("location", frame=frame, group=bone)
                if flat_keys[i] or i == len(times) - 1:
                    flats[bone].add(frame)
                prev_frame, prev_quat = frame, quat
        segment_start = times[-1] + 3
    # Handles: extremes and segment ends are flat (slow in / slow out); breakdowns flow through.
    for fc in channelbag_fcurves(arm, action):
        bone = fc.data_path.split('"')[1] if '"' in fc.data_path else ""
        points = fc.keyframe_points
        for p in points:
            p.interpolation = "BEZIER"
            p.handle_left_type = p.handle_right_type = "AUTO_CLAMPED"
        fc.update()
        for i, p in enumerate(points):
            if round(p.co.x) in flats.get(bone, ()):
                left = points[i - 1].co.x if i > 0 else p.co.x - 1
                right = points[i + 1].co.x if i < len(points) - 1 else p.co.x + 1
                p.handle_left_type = p.handle_right_type = "ALIGNED"
                p.handle_left = (p.co.x - (p.co.x - left) / 3, p.co.y)
                p.handle_right = (p.co.x + (right - p.co.x) / 3, p.co.y)
        fc.update()
    tremble = clip.get("tremble")
    if tremble:
        u0, u1, degrees = tremble
        f0, f1 = round(u0 * windup * FPS), round(u1 * windup * FPS)
        amplitude = math.sin(math.radians(degrees) / 2) * 2
        for n, fc in enumerate(channelbag_fcurves(arm, action)):
            if any(b in fc.data_path for b in ("UpperArm", "LowerArm")) and fc.data_path.endswith("rotation_quaternion") \
                    and fc.array_index in (1, 3):
                mod = fc.modifiers.new("NOISE")
                mod.scale, mod.strength, mod.phase = 2.6, amplitude, n * 7.3
                mod.use_restricted_range = True
                mod.frame_start, mod.frame_end = f0, f1
                mod.blend_in, mod.blend_out = max(1, (f1 - f0) * 0.45), 1
    for name, frame in markers.items():
        try:
            m = action.pose_markers.new(name)
            m.frame = frame
        except AttributeError:
            pass
    action["markers"] = markers
    action["windup"] = windup
    action["clip_name"] = clip["name"]
    action.frame_range = (0, max(markers.values()))
    action.use_frame_range = True
    # Reset the pose so the next Action starts clean.
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    return action


def setup_render(scene):
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "MATERIAL"
    shading.show_shadows = True
    shading.show_cavity = True
    scene.render.resolution_x = scene.render.resolution_y = 540
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("World")
    world.color = (0.62, 0.72, 0.82)
    scene.world = world
    target = bpy.data.objects.new("CamTarget", None)
    target.location = (0, 0, -0.2)
    scene.collection.objects.link(target)
    cams = {}
    for name, loc in (("Cam34", (7.5, 12.5, 2.4)), ("CamSide", (14, 0, 0.4))):
        cam = bpy.data.objects.new(name, bpy.data.cameras.new(name))
        cam.location = loc
        cam.data.lens = 50
        track = cam.constraints.new("TRACK_TO")
        track.target = target
        scene.collection.objects.link(cam)
        cams[name] = cam
    scene.camera = cams["Cam34"]
    return cams


def main():
    opts = args()
    scene = clear_scene()
    rig, parts, pivots = load_rig()
    arm, ground = build_armature(parts, pivots)
    build_meshes(arm, parts)
    build_floor(ground)
    setup_ik(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    actions = {}
    for key in cast_clips.SLOT_ORDER:
        actions[key] = build_action(arm, key, cast_clips.CLIPS[key], parts)
        print(key, dict(actions[key]["markers"]))
    arm.animation_data.action = actions["MB1"]
    setup_render(scene)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(opts["out"]))
    print("saved", opts["out"])


if __name__ == "__main__":
    main()
