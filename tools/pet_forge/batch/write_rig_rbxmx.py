"""Write each batch pet's checkout rig .rbxmx and its code.project.json mapping, matching the cloud build.

python tools/pet_forge/batch/write_rig_rbxmx.py <make_cloud_args out_dir> <rehearsal.json> [--to <dir>]

--to writes the rigs into another folder and leaves the checkout and code.project.json alone (testing).

specs.json (make_cloud_args.py) holds the review rig. rehearsal.json is the output of rehearse.luau
from your private copy: per pet, the imported MeshId and sizes, every bone whose frame the import
changed (relative CFrame and parent) and any review bone it could not place. The result is the rig
that rig_build.luau builds in the cloud, written as text with WorldPivotData as
OptionalCoordinateFrame, at world/art/Pilots/<RigName>.rbxmx and mapped under ReplicatedStorage.
Run `gate.py checkout` afterwards.
"""
import json, sys, uuid
from pathlib import Path
from xml.dom import minidom

REPO = Path(__file__).resolve().parents[3]
K = ["X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]
IDENT = [1, 0, 0, 0, 1, 0, 0, 0, 1]


def ref():
    return "RBX" + uuid.uuid4().hex.upper()


def cf(name, c):
    return f'<CoordinateFrame name="{name}">' + "".join(f"<{k}>{float(v)!r}</{k}>" for k, v in zip(K, c)) + "</CoordinateFrame>"


def v3(name, v):
    return f'<Vector3 name="{name}"><X>{float(v[0])!r}</X><Y>{float(v[1])!r}</Y><Z>{float(v[2])!r}</Z></Vector3>'


def s(name, v):
    return f'<string name="{name}">{v}</string>'


def b(name, v):
    return f'<bool name="{name}">{"true" if v else "false"}</bool>'


def rig_xml(spec, reh):
    assert not reh["missing"], f"{spec['id']}: the import could not place {reh['missing']}"
    frames = {x["name"]: (x["parent"], list(x["rel"]) + IDENT) for x in spec["bones"]}
    for name, parent, comps in reh["diffs"]:
        frames[name] = (parent, comps)
    kids = {}
    for name, (parent, _) in frames.items():
        kids.setdefault(parent, []).append(name)

    def bone(name):
        inner = "".join(bone(c) for c in kids.get(name, []))
        return f'<Item class="Bone" referent="{ref()}"><Properties>{s("Name", name)}{cf("CFrame", frames[name][1])}</Properties>{inner}</Item>'

    folders = {}
    for a in spec["art"]:
        folders.setdefault(a["folder"], []).append(a)
    art = f'<Item class="Folder" referent="{ref()}"><Properties>{s("Name", "BlockArt")}</Properties>'
    for f, parts in folders.items():
        art += f'<Item class="Folder" referent="{ref()}"><Properties>{s("Name", f)}</Properties>'
        for a in parts:
            art += (f'<Item class="Part" referent="{ref()}"><Properties>{s("Name", a["name"])}{b("Anchored", True)}{b("CanCollide", False)}'
                    f'{b("CanTouch", False)}{b("CanQuery", False)}{b("CastShadow", False)}<float name="Transparency">1</float>'
                    f'{cf("CFrame", list(a["pos"]) + IDENT)}{v3("size", a["size"])}</Properties></Item>')
        art += "</Item>"
    art += "</Item>"
    part = list(spec["part"]) + IDENT
    offset = [-c for c in spec["part"]] + IDENT
    maps = spec["maps"]
    model_ref, skin_ref = ref(), ref()
    xml = (f'<roblox version="4"><Item class="Model" referent="{model_ref}"><Properties>{s("Name", spec["rig"])}<Ref name="PrimaryPart">{skin_ref}</Ref>'
           f'<OptionalCoordinateFrame name="WorldPivotData"><CFrame>' + "".join(f"<{k}>{float(v)!r}</{k}>" for k, v in zip(K, [0, 0, 0] + IDENT)) + '</CFrame></OptionalCoordinateFrame></Properties>'
           f'<Item class="MeshPart" referent="{skin_ref}"><Properties>{s("Name", spec["skin"])}<Content name="MeshId"><url>{reh["mesh"]}</url></Content>'
           f'{v3("InitialSize", reh["meshSize"])}{v3("size", reh["size"])}{cf("CFrame", part)}{cf("PivotOffset", offset)}'
           f'{b("HasSkinnedMesh", True)}{b("Anchored", True)}{b("CanCollide", False)}{b("CanTouch", False)}{b("CanQuery", False)}{b("Massless", True)}{b("CastShadow", True)}'
           '<Content name="TextureID"><null></null></Content></Properties>'
           f'<Item class="SurfaceAppearance" referent="{ref()}"><Properties>{s("Name", "ApprovedStudFinish")}'
           + "".join(f'<Content name="{k}"><url>rbxassetid://{maps[k]}</url></Content>' for k in ("ColorMap", "NormalMap", "RoughnessMap"))
           + "</Properties></Item>"
           + "".join(bone(c) for c in kids.get("", []))
           + f"</Item>{art}"
           f'<Item class="AnimationController" referent="{ref()}"><Properties>{s("Name", "AnimationController")}</Properties>'
           f'<Item class="Animator" referent="{ref()}"><Properties>{s("Name", "Animator")}</Properties></Item></Item>'
           "</Item></roblox>")
    minidom.parseString(xml)
    return xml


def main():
    out, rehearsal = Path(sys.argv[1]), Path(sys.argv[2])
    to = Path(sys.argv[sys.argv.index("--to") + 1]) if "--to" in sys.argv else None
    specs = json.loads((out / "specs.json").read_text(encoding="utf-8"))
    raw = rehearsal.read_text(encoding="utf-8").strip()
    reh = json.loads(json.loads(raw) if raw.startswith('"') else raw)
    proj_path = REPO / "code.project.json"
    proj_bytes = proj_path.read_bytes().decode("utf-8")
    eol = "\r\n" if "\r\n" in proj_bytes else "\n"
    proj_text = proj_bytes.replace("\r\n", "\n")
    project = json.loads(proj_text)
    rs = project["tree"]["ReplicatedStorage"]
    for spec in specs:
        xml = rig_xml(spec, reh[spec["id"]])
        rel = f"world/art/Pilots/{spec['rig']}.rbxmx"
        dest = (to / f"{spec['rig']}.rbxmx") if to else REPO / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(xml, encoding="utf-8")
        if to:
            print(f"RIG {spec['id']} {dest}")
            continue
        mapped = rs.get(spec["rig"], {}).get("$path")
        if mapped != rel:
            assert mapped is None, f"{spec['rig']} is already mapped to {mapped}"
            anchor = '      "Packages": { "$path": "Packages" },'
            assert anchor in proj_text, "code.project.json layout changed; add the mapping by hand"
            proj_text = proj_text.replace(anchor, f'      "{spec["rig"]}": {{ "$path": "{rel}" }},\n' + anchor)
        nbones = xml.count('class="Bone"')
        print(f"RIG {spec['id']} {rel} bones={nbones} import_diffs={len(reh[spec['id']]['diffs'])}")
    if to:
        return
    json.loads(proj_text)
    proj_path.write_bytes(proj_text.replace("\n", eol).encode("utf-8"))
    print("next: python tools/pet_forge/batch/gate.py checkout --id <batch>")


if __name__ == "__main__":
    main()
