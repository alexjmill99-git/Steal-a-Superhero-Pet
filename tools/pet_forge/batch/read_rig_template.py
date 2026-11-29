"""Print or dump the bone/attachment layout of a game rig template (.rbxmx), in the
PrimaryPart's frame (model space). Used to build and verify body-plan templates.

uv run --with numpy python tools/pet_forge/batch/read_rig_template.py <rig.rbxmx> [out.json]
"""
import json
import sys
import xml.etree.ElementTree as ET

import numpy as np

KEYS = ["X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]


def cframe(el):
    v = [float(el.find(k).text) for k in KEYS]
    m = np.eye(4)
    m[:3, :3] = np.array(v[3:]).reshape(3, 3)
    m[:3, 3] = v[:3]
    return m


def props(item):
    return {c.get("name"): c for c in item.find("Properties")}


def read(path):
    model = ET.parse(path).getroot().find("Item")
    part = next(c for c in model.iter("Item") if c.get("class") == "MeshPart")
    pp = props(part)
    # Model:GetPivot() = PrimaryPart.CFrame * PivotOffset; poses use that basis.
    pivot = cframe(pp["CFrame"]) @ (cframe(pp["PivotOffset"]) if "PivotOffset" in pp else np.eye(4))
    inv = np.linalg.inv(pivot)
    size = props(part).get("size")
    joints = []

    def walk(item, world, parent):
        for ch in item.findall("Item"):
            cls = ch.get("class")
            d = props(ch)
            name = d["Name"].text
            if cls in ("Bone", "Attachment"):
                w = world @ cframe(d["CFrame"])
                local = inv @ w
                joints.append({"name": name, "class": cls, "parent": parent,
                               "pos": [round(float(x), 4) for x in local[:3, 3]],
                               "look": [round(float(x), 3) for x in -local[:3, 2]]})
                walk(ch, w, name)
            elif cls in ("MeshPart", "Part") and ch is part:
                walk(ch, cframe(pp["CFrame"]), "")
            elif cls in ("Folder", "Model"):
                walk(ch, world, parent)

    walk(model, pivot, "")
    lo, hi = None, None
    out = {"pivot_offset": [round(float(x), 4) for x in (cframe(pp["PivotOffset"])[:3, 3] if "PivotOffset" in pp else [0, 0, 0])],
           "pivot_rotation": cframe(pp["PivotOffset"])[:3, :3].round(3).tolist() if "PivotOffset" in pp else None,
           "rig": str(path), "mesh_size": [float(size.find(k).text) for k in "XYZ"] if size is not None else None,
           "joints": joints}
    return out


if __name__ == "__main__":
    data = read(sys.argv[1])
    if len(sys.argv) > 2:
        open(sys.argv[2], "w").write(json.dumps(data, indent=1))
    print("mesh size", data["mesh_size"])
    for j in data["joints"]:
        print(f'{j["class"][:4]} {j["name"]:<14} < {j["parent"]:<10} pos {j["pos"]}')
