-- Shared cloud rig builder for make_cloud_args.py (generalised from the S28 and S53 pilot builds, 29 Nov 2026).
-- buildRig(parent, spec) loads the uploaded stud-scale rig model, places the skinned MeshPart at the
-- review part frame with the model pivot on the floor facing -Z, applies the uploaded stud-finish maps,
-- recreates every review bone the import dropped (unweighted sockets) at its review position, adds the
-- BlockArt anchors and an AnimationController, then parents the Model to `parent`.
-- spec = { id, rig, skin, asset, maps = { ColorMap, NormalMap, RoughnessMap },
--          part = { x, y, z }, bones = { { name, parent, wx, wy, wz } } (parents first, model space),
--          art = { { folder, name, x, y, z, sx, sy, sz } } }
-- No trailing return: the bridge runs this text as a target's apply body.
local function buildRig(parent, spec)
	local container = game:GetService("InsertService"):LoadAsset(spec.asset)
	local skin = container:FindFirstChildWhichIsA("MeshPart", true)
	assert(skin and skin.HasSkinnedMesh, spec.rig .. ": the uploaded rig has no skinned MeshPart")
	local rig = Instance.new("Model")
	rig.Name = spec.rig
	skin.Name = spec.skin
	skin.Anchored, skin.CanCollide, skin.CanTouch, skin.CanQuery, skin.Massless = true, false, false, false, true
	local partCF = CFrame.new(spec.part[1], spec.part[2], spec.part[3])
	skin.CFrame = partCF
	skin.Parent = rig
	rig.PrimaryPart = skin
	skin.PivotOffset = partCF:Inverse()
	for _, d in skin:GetChildren() do
		if d:IsA("SurfaceAppearance") then
			d:Destroy()
		end
	end
	skin.TextureID = ""
	local sa = Instance.new("SurfaceAppearance")
	sa.Name = "ApprovedStudFinish"
	for key, id in spec.maps do
		sa[key] = "rbxassetid://" .. id
	end
	sa.Parent = skin
	local bones = {}
	for _, d in skin:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	for _, b in spec.bones do
		if not bones[b[1]] then
			local p = bones[b[2]]
			local bone = Instance.new("Bone")
			bone.Name = b[1]
			bone.Parent = p or skin
			local frame = if p then p.WorldCFrame else skin.CFrame
			bone.CFrame = frame:ToObjectSpace(CFrame.new(b[3], b[4], b[5]))
			bones[b[1]] = bone
		end
	end
	local art = Instance.new("Folder")
	art.Name = "BlockArt"
	for _, a in spec.art do
		local g = art:FindFirstChild(a[1])
		if not g then
			g = Instance.new("Folder")
			g.Name = a[1]
			g.Parent = art
		end
		local part = Instance.new("Part")
		part.Name = a[2]
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
		part.Transparency = 1
		part.Size = Vector3.new(a[6], a[7], a[8])
		part.CFrame = CFrame.new(a[3], a[4], a[5])
		part.Parent = g
	end
	art.Parent = rig
	local controller = Instance.new("AnimationController")
	Instance.new("Animator").Parent = controller
	controller.Parent = rig
	rig:PivotTo(CFrame.identity)
	rig.Parent = parent
	container:Destroy()
	return rig
end
