"""Emit a scoped Luau apply script for a starter rig's BlockArt and bone rest frames.

python tools/pet_forge/rig_to_luau.py world/art/Starters/SpringbackRig.rbxmx <out.luau>

The script expects `target` (the rig Model in ReplicatedStorage). It replaces
only the BlockArt folder and rewrites the CFrame of each named Bone, so the
carrier mesh, AnimationController and anything else on the rig stay intact.
Used for private Studio tests and as `apply_luau` in AgentBridge cloud plans.
"""
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def cframe(props, key):
    node = props.find(f"./CoordinateFrame[@name='{key}']")
    values = [node.findtext(axis) for axis in ("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22")]
    return ",".join(f"{float(v):.5f}".rstrip("0").rstrip(".") for v in values)


def main(src, dst):
    model = ET.parse(src).find("./Item")
    mesh = model.find("./Item[@class='MeshPart']")
    lines = ["local C, V, N = CFrame.new, Vector3.new, Color3.fromRGB", "local bones = {"]
    for bone in mesh.iterfind(".//Item[@class='Bone']"):
        props = bone.find("Properties")
        lines.append(f'\t["{props.findtext("./string[@name=\'Name\']")}"] = C({cframe(props, "CFrame")}),')
    lines.append("}")
    lines.append("local parts = {")
    folder = next(f for f in model.findall("./Item[@class='Folder']") if f.findtext("./Properties/string[@name='Name']") == "BlockArt")
    face = None
    for group in folder.findall("./Item"):
        joint = group.findtext("./Properties/string[@name='Name']")
        for part in group.findall("./Item[@class='Part']"):
            props = part.find("Properties")
            name = props.findtext("./string[@name='Name']")
            color = int(props.findtext("./Color3uint8[@name='Color3uint8']")) & 0xFFFFFF
            size = props.find("./Vector3[@name='size']")
            sx, sy, sz = (float(size.findtext(a)) for a in "XYZ")
            decal = part.find("./Item[@class='Decal']")
            if decal is not None:
                face = decal.findtext("./Properties/Content[@name='Texture']/url")
            lines.append(
                f'\t{{"{joint}","{name}",C({cframe(props, "CFrame")}),V({sx:.4f},{sy:.4f},{sz:.4f}),'
                f'N({color >> 16},{(color >> 8) & 255},{color & 255}){",true" if decal is not None else ""}}},'
            )
    lines.append("}")
    lines.append(f'local FACE = "{face}"')
    lines.append('''
local carrier = target:FindFirstChildWhichIsA("MeshPart")
for _, bone in carrier:GetDescendants() do
	if bone:IsA("Bone") and bones[bone.Name] then
		bone.CFrame = bones[bone.Name]
	end
end
local old = target:FindFirstChild("BlockArt")
if old then
	old:Destroy()
end
local art = Instance.new("Folder")
art.Name = "BlockArt"
local groups = {}
for _, row in parts do
	local group = groups[row[1]]
	if not group then
		group = Instance.new("Folder")
		group.Name = row[1]
		group.Parent = art
		groups[row[1]] = group
	end
	local part = Instance.new("Part")
	part.Name = row[2]
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Size = row[4]
	part.CFrame = row[3]
	part.Color = row[5]
	if row[6] then
		local decal = Instance.new("Decal")
		decal.Name = "FacePainting"
		decal.Face = Enum.NormalId.Front
		decal.Texture = FACE
		decal.Parent = part
	end
	part.Parent = group
end
art.Parent = target
''')
    Path(dst).write_text("\n".join(lines), encoding="utf-8")
    print(f"{dst}: {len(lines)} lines")


if __name__ == "__main__":
    main(*sys.argv[1:3])
