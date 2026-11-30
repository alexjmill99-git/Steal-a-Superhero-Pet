"""Build the cloud integration for a group of reviewed batch pets (at most 10 per cloud turn).

python tools/pet_forge/batch/make_cloud_args.py <out_dir> --agent <bridge agent id> [--label "<words>"]
       [--rbxmx S05=<review rig .rbxmx>] S05 S06 ...

Inputs per pet:
- settings/<ID>.json;
- convert_rig's review rig at <work>/tripo-rig/<RigName>.rbxmx (or rig.review_rbxmx / --rbxmx);
- the upload receipts tools/pet_forge/species/<ID>-batch-receipts.json from upload_batch.js
  (RigStuds plus Color/Normal/Roughness);
- the pet's row in the checkout BodyPlanProfiles.luau, with rig = "<RigName>";
- optional settings rig.catalog_line {"from": <cloud line>, "to": <checkout line>}, for the line that
  follows `catalog.species.<ID> = ` in PetPassiveCatalog.

Writes to out_dir:
  specs.json            the per-pet data the other outputs were built from
  rehearse.luau         run in your private copy (Edit). It builds every rig from its upload in a
                        scratch folder and returns a compact JSON of what the import changed. Save
                        that output as rehearsal.json, then run write_rig_rbxmx.py.
  cloud-turn-args.json  request_cloud_turn arguments: one ReplicatedStorage target that builds every
                        rig (the bridge allows one target per path), one row-scoped BodyPlanProfiles
                        target and, if any pet changes it, one PetPassiveCatalog target
  rollback-<ID>-args.json  a scoped request_cloud_turn plan that removes just that pet again
  play-seed.luau, play-probe-<n>.luau  the main-place Play check (main_play_check.luau)

Does not handle a changed BodyPlanKinds module or a pet already in the cloud; those need a hand target.
Titles carry words only (the bridge also drops digits from version notes).
"""
import argparse, json, re
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
RS = ["ReplicatedStorage"]
PROFILES = RS + ["Shared", "Pets", "BodyPlanProfiles"]
CATALOG = RS + ["Shared", "Pets", "PetPassiveCatalog"]
MAX_PETS = 10


def num(el, tag):
    return float(el.find(tag).text)


def parse_rig(path):
    root = ET.parse(path).getroot()
    model = root.find("Item[@class='Model']")
    skin = model.find("Item[@class='MeshPart']")
    props = skin.find("Properties")
    cf = props.find("CoordinateFrame[@name='CFrame']")
    part = [num(cf, k) for k in ("X", "Y", "Z")]
    bones = []

    def walk(item, parent, base):
        for b in item.findall("Item[@class='Bone']"):
            p = b.find("Properties")
            c = p.find("CoordinateFrame[@name='CFrame']")
            rel = [num(c, k) for k in ("X", "Y", "Z")]
            rot = [num(c, k) for k in ("R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22")]
            assert max(abs(a - e) for a, e in zip(rot, (1, 0, 0, 0, 1, 0, 0, 0, 1))) < 1e-6, f"{path}: review bones are axis aligned"
            world = [base[i] + rel[i] for i in range(3)]
            name = p.find("string[@name='Name']").text
            bones.append({"name": name, "parent": parent, "rel": rel, "world": world})
            walk(b, name, world)
    walk(skin, "", part)
    art = []
    for folder in model.findall("Item[@class='Folder']"):
        if folder.find("Properties/string[@name='Name']").text != "BlockArt":
            continue
        for g in folder.findall("Item[@class='Folder']"):
            gname = g.find("Properties/string[@name='Name']").text
            for prt in g.findall("Item[@class='Part']"):
                pp = prt.find("Properties")
                c, s = pp.find("CoordinateFrame[@name='CFrame']"), pp.find("Vector3[@name='size']")
                art.append({"folder": gname, "name": pp.find("string[@name='Name']").text,
                            "pos": [num(c, k) for k in ("X", "Y", "Z")], "size": [num(s, k) for k in ("X", "Y", "Z")]})
    return {"skin": props.find("string[@name='Name']").text, "part": part, "bones": bones, "art": art,
            "size": [num(props.find("Vector3[@name='size']"), k) for k in ("X", "Y", "Z")]}


def profile_block(src, pid):
    m = re.search(r"\n(\t" + pid + r" = \{\n.*?\n\t\},\n)", src, re.S)
    assert m, f"{pid}: no row in the checkout BodyPlanProfiles.luau (rerun make_profiles.py)"
    block = m.group(1)
    assert "]==]" not in block
    kind = re.search(r'\n\t\tkind = "(\w+)"', block).group(1)
    rig = re.search(r'\n\t\trig = "(\w+)"', block)
    hover = re.search(r"\n\t\thover = \{\n\t\t\tstuds = ([-\d.]+),", block)
    return block, kind, rig and rig.group(1), float(hover.group(1)) if hover else None


def lua(v):
    """Luau literal for plain JSON data."""
    if isinstance(v, dict):
        return "{" + ", ".join(f"[{json.dumps(k)}] = {lua(x)}" for k, x in v.items()) + "}"
    if isinstance(v, (list, tuple)):
        return "{" + ", ".join(lua(x) for x in v) + "}"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return repr(round(v, 6))
    if v is None:
        return "nil"
    return json.dumps(v)


def long(s):
    level = "="
    while f"]{level}]" in s:
        level += "="
    return f"[{level}[{s}]{level}]"


BUILDER = (HERE / "rig_build.luau").read_text(encoding="utf-8")


def specs_lua(specs):
    rows = []
    for s in specs:
        rows.append(lua({"id": s["id"], "rig": s["rig"], "skin": s["skin"], "asset": s["asset"], "maps": s["maps"],
                         "part": s["part"], "bones": [[b["name"], b["parent"], *b["world"]] for b in s["bones"]],
                         "art": [[a["folder"], a["name"], *a["pos"], *a["size"]] for a in s["art"]]}))
    return "local SPECS = {\n\t" + ",\n\t".join(rows) + ",\n}\n"


FINGER = '''local function finger(m)
	if not m then return "absent" end
	local p = m.PrimaryPart
	local nb, art = 0, 0
	if p then for _, d in p:GetDescendants() do if d:IsA("Bone") then nb += 1 end end end
	local f = m:FindFirstChild("BlockArt")
	if f then for _, d in f:GetDescendants() do if d:IsA("BasePart") then art += 1 end end end
	local sa = p and p:FindFirstChildOfClass("SurfaceAppearance")
	return string.format("bones=%d art=%d sa=%s", nb, art, sa and sa.ColorMap or "none")
end
'''


def expected_finger(s):
    return f"bones={len(s['bones'])} art={len(s['art'])} sa=rbxassetid://{s['maps']['ColorMap']}"


def rig_target(specs, forward=True):
    names = lua([s["rig"] for s in specs])
    read = FINGER + f"local out = {{}}\nfor _, n in {names} do table.insert(out, n .. \":\" .. finger(target:FindFirstChild(n))) end\nreturn table.concat(out, \";\")"
    absent = ";".join(f"{s['rig']}:absent" for s in specs)
    present = ";".join(f"{s['rig']}:{expected_finger(s)}" for s in specs)
    build = BUILDER + specs_lua(specs) + "for _, spec in SPECS do\n\tif not target:FindFirstChild(spec.rig) then buildRig(target, spec) end\nend"
    remove = f"for _, n in {names} do\n\tlocal m = target:FindFirstChild(n)\n\tif m then m:Destroy() end\nend"
    t = {"path": RS, "before": absent, "after": present, "read_luau": read, "apply_luau": build, "rollback_luau": remove}
    if not forward:
        t.update(before=present, after=absent, apply_luau=remove, rollback_luau=build)
    return t


def profile_target(specs, forward=True):
    ids = [s["id"] for s in specs]
    read = ('local src = game:GetService("ScriptEditorService"):GetEditorSource(target):gsub("\\r\\n", "\\n")\n'
            "local out = {}\n"
            f"for _, id in {lua(ids)} do\n"
            '\tlocal s = src:find("\\n\\t" .. id .. " = {", 1, true)\n'
            '\tif not s then table.insert(out, id .. ":absent") else\n'
            '\t\tlocal e = src:find("\\n\\t},\\n", s, true) or #src\n'
            "\t\tlocal body = src:sub(s, e)\n"
            '\t\ttable.insert(out, string.format("%s:kind=%s rig=%s", id, body:match(\'kind = "(%w+)"\') or "?", body:match(\'rig = "(%w+)"\') or "?"))\n'
            "\tend\nend\nreturn table.concat(out, \";\")")
    absent = ";".join(f"{s['id']}:absent" for s in specs)
    present = ";".join(f"{s['id']}:kind={s['kind']} rig={s['rig']}" for s in specs)
    blocks = "local BLOCKS = {\n" + "".join(f"\t{{{json.dumps(s['id'])}, {long(s['block'])}}},\n" for s in specs) + "}\n"
    insert = (blocks + 'game:GetService("ScriptEditorService"):UpdateSourceAsync(target, function(current)\n'
              '\tlocal text = current:gsub("\\r\\n", "\\n")\n'
              "\tfor _, b in BLOCKS do\n"
              '\t\tif not text:find("\\n\\t" .. b[1] .. " = {", 1, true) then\n'
              '\t\t\tlocal i = text:find("\\n}%s*$")\n'
              "\t\t\tif not i then return nil end\n"
              "\t\t\ttext = text:sub(1, i) .. b[2] .. text:sub(i + 1)\n"
              "\t\tend\n\tend\n\treturn text\nend)")
    remove = ('game:GetService("ScriptEditorService"):UpdateSourceAsync(target, function(current)\n'
              '\tlocal text = current:gsub("\\r\\n", "\\n")\n'
              f"\tfor _, id in {lua(ids)} do\n"
              '\t\tlocal s = text:find("\\n\\t" .. id .. " = {", 1, true)\n'
              "\t\tif s then\n"
              '\t\t\tlocal e = select(2, text:find("\\n\\t},\\n", s, true))\n'
              "\t\t\tif e then text = text:sub(1, s) .. text:sub(e + 1) end\n"
              "\t\tend\n\tend\n\treturn text\nend)")
    t = {"path": PROFILES, "before": absent, "after": present, "read_luau": read, "apply_luau": insert, "rollback_luau": remove}
    if not forward:
        t.update(before=present, after=absent, apply_luau=remove, rollback_luau=insert)
    return t


def catalog_target(specs, forward=True):
    rows = [s for s in specs if s.get("catalog")]
    if not rows:
        return None
    ids = [s["id"] for s in rows]
    read = ('local src = game:GetService("ScriptEditorService"):GetEditorSource(target)\n'
            "local out = {}\n"
            f"for _, id in {lua(ids)} do\n"
            '\tlocal found, hit = "missing", false\n'
            '\tfor l in (src .. "\\n"):gmatch("([^\\n]*)\\n") do\n'
            '\t\tl = l:gsub("\\r$", "")\n'
            "\t\tif hit then found = l break end\n"
            '\t\tif l:find("catalog.species." .. id .. " = ", 1, true) then hit = true end\n'
            "\tend\n\ttable.insert(out, found)\nend\nreturn table.concat(out, \"\\n\")")
    old = "\n".join(s["catalog"]["from"] for s in rows)
    new = "\n".join(s["catalog"]["to"] for s in rows)

    def swap(pairs):
        body = "local SWAPS = {\n" + "".join(f"\t{{{long(a)}, {long(b)}}},\n" for a, b in pairs) + "}\n"
        return (body + 'game:GetService("ScriptEditorService"):UpdateSourceAsync(target, function(current)\n'
                "\tlocal text = current\n\tfor _, p in SWAPS do\n"
                "\t\tlocal s, e = text:find(p[1], 1, true)\n\t\tif not s then return nil end\n"
                "\t\ttext = text:sub(1, s - 1) .. p[2] .. text:sub(e + 1)\n\tend\n\treturn text\nend)")
    fwd = swap([(s["catalog"]["from"], s["catalog"]["to"]) for s in rows])
    back = swap([(s["catalog"]["to"], s["catalog"]["from"]) for s in rows])
    t = {"path": CATALOG, "before": old, "after": new, "read_luau": read, "apply_luau": fwd, "rollback_luau": back}
    if not forward:
        t.update(before=new, after=old, apply_luau=back, rollback_luau=fwd)
    return t


def edit_check(specs, forward=True):
    if not forward:
        return ('local RS = game:GetService("ReplicatedStorage")\n'
                f"for _, n in {lua([s['rig'] for s in specs])} do if RS:FindFirstChild(n) then return false end end\nreturn true")
    rigs = lua([{"rig": s["rig"], "bones": len(s["bones"]), "cast": any(b["name"] == "CastOrigin" for b in s["bones"])} for s in specs])
    prof = lua({s["id"]: {"rig": s["rig"], "kind": s["kind"]} for s in specs})
    to_lines = lua([s["catalog"]["to"] for s in specs if s.get("catalog")])
    return f'''local RS = game:GetService("ReplicatedStorage")
local SES = game:GetService("ScriptEditorService")
for _, r in {rigs} do
	local m = RS:FindFirstChild(r.rig)
	if not (m and m:IsA("Model") and m.PrimaryPart and m.PrimaryPart.MeshId ~= "") then return false end
	if r.cast and not m:FindFirstChild("CastOrigin", true) then return false end
	local nb = 0
	for _, d in m.PrimaryPart:GetDescendants() do if d:IsA("Bone") then nb += 1 end end
	if nb ~= r.bones then return false end
end
local clone = RS.Shared.Pets.BodyPlanProfiles:Clone()
clone.Source = SES:GetEditorSource(RS.Shared.Pets.BodyPlanProfiles)
local ok, P = pcall(require, clone)
clone:Destroy()
if not ok then return false end
for id, want in {prof} do
	local p = P[id]
	if not (p and p.rig == want.rig and p.kind == want.kind) then return false end
end
local cat = SES:GetEditorSource(RS.Shared.Pets.PetPassiveCatalog)
for _, line in {to_lines} do if not cat:find(line, 1, true) then return false end end
return true'''


REHEARSE = '''-- Rehearsal for make_cloud_args.py: run in your PRIVATE copy in Edit. Builds each rig from its upload in
-- a scratch folder, reports what the import changed against the review rig, and removes the folder.
-- Save the returned JSON as rehearsal.json for write_rig_rbxmx.py.
local HttpService = game:GetService("HttpService")
local scratch = Instance.new("Folder")
scratch.Name = "RigRehearsal"
scratch.Parent = game:GetService("ServerStorage")
local REVIEW = %s
local report = {}
local ok, err = pcall(function()
	for _, spec in SPECS do
		local rig = buildRig(scratch, spec)
		local skin = rig.PrimaryPart
		local rel = REVIEW[spec.id]
		local diffs, seen = {}, {}
		for _, b in skin:GetDescendants() do
			if b:IsA("Bone") then
				seen[b.Name] = true
				local want = rel[b.Name]
				local c = b.CFrame
				local _, angle = c:ToAxisAngle()
				local moved = not want or (c.Position - Vector3.new(want[1], want[2], want[3])).Magnitude > 1e-3 or math.abs(angle) > 1e-4
				if moved then
					local cx = { c:GetComponents() }
					for i, v in cx do cx[i] = math.round(v * 1e6) / 1e6 end
					table.insert(diffs, { b.Name, b.Parent.Name == skin.Name and "" or b.Parent.Name, cx })
				end
			end
		end
		local missing = {}
		for name in rel do if not seen[name] then table.insert(missing, name) end end
		report[spec.id] = { mesh = skin.MeshId, meshSize = { skin.MeshSize.X, skin.MeshSize.Y, skin.MeshSize.Z },
			size = { skin.Size.X, skin.Size.Y, skin.Size.Z }, diffs = diffs, missing = missing }
	end
end)
scratch:Destroy()
if not ok then error(err) end
return HttpService:JSONEncode(report)
'''


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("ids", nargs="+")
    ap.add_argument("--agent", required=True)
    ap.add_argument("--label", default="")
    ap.add_argument("--rbxmx", action="append", default=[], help="ID=path to the review rig")
    a = ap.parse_args()
    assert len(a.ids) <= MAX_PETS, f"at most {MAX_PETS} pets per cloud turn (64 targets, 180 s turn)"
    over = dict(x.split("=", 1) for x in a.rbxmx)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    prof_src = (REPO / "src/shared/Pets/BodyPlanProfiles.luau").read_text(encoding="utf-8").replace("\r\n", "\n")
    cat_src = (REPO / "src/shared/Pets/PetPassiveCatalog.luau").read_text(encoding="utf-8").replace("\r\n", "\n")
    specs = []
    for pid in a.ids:
        S = json.loads((HERE / "settings" / f"{pid}.json").read_text(encoding="utf-8"))
        R = S["rig"]
        rig_name = R["rig_name"]
        review = Path(over.get(pid) or R.get("review_rbxmx") or Path(S["work"]) / "tripo-rig" / f"{rig_name}.rbxmx")
        receipts = json.loads((REPO / "tools/pet_forge/species" / f"{pid}-batch-receipts.json").read_text(encoding="utf-8"))
        missing = [k for k in ("RigStuds", "Color", "Normal", "Roughness") if not receipts.get(k, {}).get("assetId")]
        assert not missing, f"{pid}: no uploaded asset for {missing} (run studs_glb.py and upload_batch.js)"
        block, kind, prow_rig, hover = profile_block(prof_src, pid)
        assert prow_rig == rig_name, f"{pid}: profile row rig {prow_rig!r} != settings rig_name {rig_name!r}"
        rig = parse_rig(review)
        assert len(rig["bones"]) <= 26, f"{pid}: {len(rig['bones'])} bones+sockets > 26"
        spec = {"id": pid, "name": S["name"], "rig": rig_name, "review": str(review), "kind": kind, "hover": hover,
                "block": block, "asset": int(receipts["RigStuds"]["assetId"]),
                "maps": {f"{k}Map": int(receipts[k]["assetId"]) for k in ("Color", "Normal", "Roughness")}, **rig}
        cl = R.get("catalog_line")
        if cl:
            assert ("catalog.species." + pid + " = ") in cat_src and cl["to"] in cat_src, f"{pid}: checkout catalog lacks the 'to' line"
            spec["catalog"] = cl
        specs.append(spec)

    words = re.sub(r"[^A-Za-z ,'-]+", " ", a.label).strip()
    title = ("agent rig integration" + (": " + words if words else "") + ": skinned companion rigs and motion profile rows")[:170]
    targets = [t for t in (rig_target(specs), profile_target(specs), catalog_target(specs)) if t]
    args = {"agent": a.agent, "wait_seconds": 60, "plan": {"title": title, "targets": targets, "edit_check": edit_check(specs)}}
    (out / "cloud-turn-args.json").write_text(json.dumps(args, indent=1), encoding="utf-8")
    for s in specs:
        back = [t for t in (rig_target([s], False), profile_target([s], False), catalog_target([s], False)) if t]
        rb = {"agent": a.agent, "wait_seconds": 60,
              "plan": {"title": "agent rig rollback: remove one companion rig and its motion profile row", "targets": back,
                       "edit_check": edit_check([s], False)}}
        (out / f"rollback-{s['id']}-args.json").write_text(json.dumps(rb, indent=1), encoding="utf-8")
    review_rel = {s["id"]: {b["name"]: b["rel"] for b in s["bones"]} for s in specs}
    (out / "rehearse.luau").write_text(BUILDER + specs_lua(specs) + REHEARSE % lua(review_rel), encoding="utf-8")
    template = (HERE / "main_play_check.luau").read_text(encoding="utf-8")
    pets = [{"id": s["id"], "skin": s["skin"], "hover": s["hover"] or 0, "bones": len(s["bones"])} for s in specs]
    (out / "play-seed.luau").write_text(template.replace('local MODE = "probe"', 'local MODE = "seed"').replace("local PETS = {}", "local PETS = " + lua(pets)), encoding="utf-8")
    for n, i in enumerate(range(0, len(pets), 5), 1):
        part = pets[i:i + 5]
        (out / f"play-probe-{n}.luau").write_text(template.replace("local PETS = {}", "local PETS = " + lua(part)), encoding="utf-8")
    (out / "specs.json").write_text(json.dumps(specs, indent=1), encoding="utf-8")
    size = (out / "cloud-turn-args.json").stat().st_size
    print(f"CLOUD_ARGS {out} pets={len(specs)} targets={len(targets)} bytes={size}")
    for s in specs:
        print(f"  {s['id']} {s['rig']} bones={len(s['bones'])} art={len(s['art'])} kind={s['kind']} hover={s['hover']} catalog={'yes' if s.get('catalog') else 'no'}")
    print("next: run rehearse.luau in your private copy (Edit), save its output as rehearsal.json, then\n"
          f"  python tools/pet_forge/batch/write_rig_rbxmx.py {out} {out / 'rehearsal.json'}")


if __name__ == "__main__":
    main()
