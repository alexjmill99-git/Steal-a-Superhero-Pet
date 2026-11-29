"""Turn build/casts.json into KeyframeSequence .rbxm files with Rojo.

  python tools/avatar_cast/make_rbxm.py [--xml]

Two variants per key:
  AvatarCast_<KEY>        full body (pelvis and IK legs included), played while standing
  AvatarCast_<KEY>_Upper  waist up, chest twist folded into the waist; the pelvis and legs stay
                          with the walk/run animation, played while moving
Parent poses that only carry children have Weight 0, so they never override that joint.
Keyframes named after markers (Release, End, Stop, and A/B segment markers on MB1) let the
game read times with AnimationTrack:GetTimeOfKeyframe. Frames that linear interpolation
reproduces within tolerance are dropped.
"""
import json
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.path.join(HERE, "build")
ROT_TOL = math.radians(0.35)
POS_TOL = 0.004

UPPER_TREE = {
    "UpperTorso": ("Waist", ["Head", "RightUpperArm", "LeftUpperArm"]),
    "Head": ("Neck", []),
    "RightUpperArm": ("RightShoulder", ["RightLowerArm"]),
    "RightLowerArm": ("RightElbow", ["RightHand"]),
    "RightHand": ("RightWrist", []),
    "LeftUpperArm": ("LeftShoulder", ["LeftLowerArm"]),
    "LeftLowerArm": ("LeftElbow", ["LeftHand"]),
    "LeftHand": ("LeftWrist", []),
}
LEG_TREE = {
    "RightUpperLeg": ("RightHip", ["RightLowerLeg"]),
    "RightLowerLeg": ("RightKnee", ["RightFoot"]),
    "RightFoot": ("RightAnkle", []),
    "LeftUpperLeg": ("LeftHip", ["LeftLowerLeg"]),
    "LeftLowerLeg": ("LeftKnee", ["LeftFoot"]),
    "LeftFoot": ("LeftAnkle", []),
}


def quat(cf):
    r = [cf[3:6], cf[6:9], cf[9:12]]
    tr = r[0][0] + r[1][1] + r[2][2]
    if tr > 0:
        s = math.sqrt(tr + 1) * 2
        q = ((r[2][1] - r[1][2]) / s, (r[0][2] - r[2][0]) / s, (r[1][0] - r[0][1]) / s, 0.25 * s)
    elif r[0][0] > r[1][1] and r[0][0] > r[2][2]:
        s = math.sqrt(1 + r[0][0] - r[1][1] - r[2][2]) * 2
        q = (0.25 * s, (r[0][1] + r[1][0]) / s, (r[0][2] + r[2][0]) / s, (r[2][1] - r[1][2]) / s)
    elif r[1][1] > r[2][2]:
        s = math.sqrt(1 + r[1][1] - r[0][0] - r[2][2]) * 2
        q = ((r[0][1] + r[1][0]) / s, 0.25 * s, (r[1][2] + r[2][1]) / s, (r[0][2] - r[2][0]) / s)
    else:
        s = math.sqrt(1 + r[2][2] - r[0][0] - r[1][1]) * 2
        q = ((r[0][2] + r[2][0]) / s, (r[1][2] + r[2][1]) / s, 0.25 * s, (r[1][0] - r[0][1]) / s)
    n = math.sqrt(sum(c * c for c in q))
    return tuple(c / n for c in q)


def angle_between(a, b):
    d = abs(sum(x * y for x, y in zip(a, b)))
    return 2 * math.acos(min(1.0, d))


def slerp(a, b, t):
    d = sum(x * y for x, y in zip(a, b))
    if d < 0:
        b, d = tuple(-c for c in b), -d
    if d > 0.9995:
        q = tuple(x + (y - x) * t for x, y in zip(a, b))
    else:
        th = math.acos(d)
        s = math.sin(th)
        q = tuple((math.sin((1 - t) * th) * x + math.sin(t * th) * y) / s for x, y in zip(a, b))
    n = math.sqrt(sum(c * c for c in q))
    return tuple(c / n for c in q)


def reduce(frames, names, forced):
    """Indices to keep: drop frames that interpolation between kept neighbours reproduces."""
    data = [{n: (quat(f["j"][n]), f["j"][n][:3]) for n in names} for f in frames]
    times = [f["t"] for f in frames]

    def fits(i, k):
        for m in range(i + 1, k):
            t = (times[m] - times[i]) / (times[k] - times[i])
            for n in names:
                qa, pa = data[i][n]
                qb, pb = data[k][n]
                qm, pm = data[m][n]
                if angle_between(slerp(qa, qb, t), qm) > ROT_TOL:
                    return False
                if math.dist([x + (y - x) * t for x, y in zip(pa, pb)], pm) > POS_TOL:
                    return False
        return True

    keep = [0]
    i = 0
    last = len(frames) - 1
    while i < last:
        k = i + 1
        while k + 1 <= last and k not in forced and fits(i, k + 1):
            k += 1
        keep.append(k)
        i = k
    return keep


def cframe_value(cf):
    return {"CFrame": {"position": cf[:3], "orientation": [cf[3:6], cf[6:9], cf[9:12]]}}


IDENTITY = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]


def pose(name, cf, weight, children):
    return {"name": name, "className": "Pose",
            "properties": {"CFrame": cframe_value(cf), "Weight": {"Float32": weight},
                           "EasingStyle": {"Enum": 0}},
            "children": children}


def subtree(part, row, tree, waist_key):
    joint, kids = tree[part]
    key = waist_key if part == "UpperTorso" else joint
    return pose(part, row[key], 1, [subtree(k, row, tree, waist_key) for k in kids])


def keyframe_tree(row, upper):
    if upper:
        lower = pose("LowerTorso", IDENTITY, 0, [subtree("UpperTorso", row, UPPER_TREE, "Waist_upper")])
    else:
        tree = dict(UPPER_TREE, **LEG_TREE)
        lower = pose("LowerTorso", row["Root"], 1, [
            subtree("UpperTorso", row, tree, "Waist"),
            subtree("RightUpperLeg", row, tree, None), subtree("LeftUpperLeg", row, tree, None)])
    return [pose("HumanoidRootPart", IDENTITY, 0, [lower])]


def build(key, clip, upper, xml):
    frames = clip["frames"]
    names = ["Waist_upper", "Neck", "RightShoulder", "RightElbow", "RightWrist", "LeftShoulder",
             "LeftElbow", "LeftWrist"]
    if not upper:
        names = ["Root", "Waist", "Neck", "RightShoulder", "RightElbow", "RightWrist", "LeftShoulder",
                 "LeftElbow", "LeftWrist", "RightHip", "RightKnee", "RightAnkle", "LeftHip", "LeftKnee",
                 "LeftAnkle"]
    times = [f["t"] for f in frames]
    marker_at = {}
    for name, t in clip["markers"].items():
        idx = min(range(len(times)), key=lambda i: abs(times[i] - t))
        marker_at.setdefault(idx, []).append(name)
    keep = reduce(frames, names, set(marker_at))
    children = []
    for idx in keep:
        f = frames[idx]
        labels = marker_at.get(idx, [])
        kf_children = keyframe_tree(f["j"], upper)
        for label in labels:
            kf_children.append({"name": label, "className": "KeyframeMarker", "properties": {"Value": label}})
        children.append({"name": labels[0] if labels else "Keyframe", "className": "Keyframe",
                         "properties": {"Time": {"Float32": f["t"]}}, "children": kf_children})
    name = "AvatarCast_" + key + ("_Upper" if upper else "")
    model = {"className": "KeyframeSequence",
             "properties": {"Loop": False, "Priority": {"Enum": 2}}, "children": children}
    model_path = os.path.join(BUILD, name + ".model.json")
    with open(model_path, "w") as fh:
        json.dump(model, fh, separators=(",", ":"))
    project_path = os.path.join(BUILD, name + ".project.json")
    with open(project_path, "w") as fh:
        json.dump({"name": name, "tree": {"$path": name + ".model.json"}}, fh)
    outputs = [name + ".rbxm"] + ([name + ".rbxmx"] if xml else [])
    for output in outputs:
        subprocess.run(["rojo", "build", project_path, "-o", os.path.join(BUILD, output)], check=True,
                       capture_output=True)
    print(f"{name}: {len(keep)}/{len(frames)} keyframes, markers {sorted(clip['markers'])}")
    return name


def main():
    xml = "--xml" in sys.argv
    with open(os.path.join(BUILD, "casts.json")) as fh:
        data = json.load(fh)
    built = {}
    for key, clip in data["clips"].items():
        built[key] = {"full": build(key, clip, False, xml), "upper": build(key, clip, True, xml),
                      "markers": clip["markers"], "windup": clip["windup"], "name": clip["name"]}
    with open(os.path.join(BUILD, "manifest.json"), "w") as fh:
        json.dump(built, fh, indent=2)


if __name__ == "__main__":
    main()
