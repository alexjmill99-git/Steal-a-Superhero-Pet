-- Stage a forged pet for the owner's still review (pipeline gate B).
-- Run in a PRIVATE Studio duplicate, Edit mode, through execute_luau. Fill in CONFIG first.
-- It builds everything under workspace.ForgeReview and touches nothing else.
local CONFIG = {
	name = "S02Forge",            -- model name under ForgeReview
	assetId = 0,                  -- from tools/pet_forge/upload_forge.js
	palette = {},                 -- forge.json "palette": key -> hex, e.g. c0 = "06183a"
	faceAssetId = 0,              -- species face decal image, 0 for none
	faceHeight = 0.60,            -- forge.json face.y as a fraction of body height
	faceSize = 1.15,              -- decal plate edge in studs
	slotX = 0,                    -- where to stand on the review floor
	hover = 0,                    -- studs above the floor (fliers only)
	studsPerTile = 0.5,           -- roster default; gives about 10 studs across a 1.9-stud body
	noStud = {},                  -- palette keys that stay smooth (belly, membrane), e.g. { c1 = true }
}
local BASE = Vector3.new(0, 600, 0)
-- From tools/pet_forge/stud-map-receipts.json. Update these when make_stud_maps.py changes.
local STUD_MAPS = { color = 134192331109422, normal = 86077201186558, roughness = 105908395125432 }

local MS = game:GetService("MaterialService")
local variantName = "PetStud"   -- the same shared variant bind_rig.luau uses
local mv = MS:FindFirstChild(variantName)
if not mv then
	mv = Instance.new("MaterialVariant")
	mv.Name = variantName
	mv.BaseMaterial = Enum.Material.Plastic
	mv.ColorMap = "rbxassetid://" .. STUD_MAPS.color
	mv.NormalMap = "rbxassetid://" .. STUD_MAPS.normal
	mv.RoughnessMap = "rbxassetid://" .. STUD_MAPS.roughness
	mv.MaterialPattern = Enum.MaterialPattern.Regular
	mv.Parent = MS
end
mv.StudsPerTile = CONFIG.studsPerTile

local folder = workspace:FindFirstChild("ForgeReview")
if not folder then
	folder = Instance.new("Folder"); folder.Name = "ForgeReview"; folder.Parent = workspace
	local floor = Instance.new("Part"); floor.Name = "Floor"; floor.Anchored = true
	floor.Size = Vector3.new(80, 1, 40); floor.Position = BASE - Vector3.new(0, 0.5, 0)
	floor.Color = Color3.fromRGB(140, 220, 90); floor.TopSurface = Enum.SurfaceType.Studs; floor.Parent = folder
end
local old = folder:FindFirstChild(CONFIG.name); if old then old:Destroy() end

local loaded = game:GetService("InsertService"):LoadAsset(CONFIG.assetId)
local model = Instance.new("Model"); model.Name = CONFIG.name
for _, d in loaded:GetDescendants() do
	if d:IsA("MeshPart") then
		local key = d.Name:match("__(%w+)")
		d.Color = Color3.fromHex(CONFIG.palette[key] or "ff00ff")   -- magenta marks a missing palette key
		d.Material = Enum.Material.Plastic
		d.MaterialVariant = if CONFIG.noStud[key] then "" else variantName
		if key == "paintedFace" then
			d.Color = Color3.new(1, 1, 1)
			d.MaterialVariant = ""
		end
		d.Anchored = true; d.CanCollide = false
		d.Parent = model
	end
end
loaded:Destroy()
model.Parent = folder
model:ScaleTo(1 / 0.28)                     -- forge.glb is exported at 0.28 m per stud
-- The importer leaves the muzzle toward +Z. The game's rigs face -Z, so turn it and stand it on the slot.
local cf, size = model:GetBoundingBox()
local target = CFrame.new(BASE + Vector3.new(CONFIG.slotX, CONFIG.hover + size.Y / 2, 0)) * CFrame.Angles(0, math.pi, 0)
local move = target * cf:Inverse()
for _, p in model:GetChildren() do p.CFrame = move * p.CFrame end

if CONFIG.faceAssetId ~= 0 and not model:FindFirstChild("Head__paintedFace") then
	cf, size = model:GetBoundingBox()
	local y = cf.Position.Y - size.Y / 2 + CONFIG.faceHeight * size.Y
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include; params.FilterDescendantsInstances = { model }
	local hit = workspace:Raycast(Vector3.new(cf.Position.X, y, cf.Position.Z - 20), Vector3.new(0, 0, 40), params)
	if hit then
		local plate = Instance.new("Part"); plate.Name = "FacePlate"; plate.Anchored = true; plate.CanCollide = false
		plate.Transparency = 1; plate.Size = Vector3.new(CONFIG.faceSize, CONFIG.faceSize, 0.04)
		plate.CFrame = CFrame.new(cf.Position.X, y, hit.Position.Z - 0.04)
		local decal = Instance.new("Decal"); decal.Face = Enum.NormalId.Front
		decal.Texture = "rbxassetid://" .. CONFIG.faceAssetId; decal.Parent = plate
		plate.Parent = model
	end
end
cf, size = model:GetBoundingBox()
return ("%s staged: %s studs at x=%d, variant %s"):format(CONFIG.name, tostring(size), CONFIG.slotX, variantName)
