-- Bind a forged, bone-split pet mesh onto a rig template (pipeline step 6).
-- Run in a PRIVATE Studio duplicate, Edit mode, through execute_luau. Fill in CONFIG first.
-- It replaces only <rig>.BlockArt and moves the listed bones to the forged joints.
-- The carrier mesh, sockets, controller and every animation stay as they are, so the
-- species' existing pose code drives the new pieces without change.
local CONFIG = {
	rig = "EchowingRig",          -- template Model in ReplicatedStorage
	assetId = 0,                  -- from tools/pet_forge/upload_forge.js (bone-split forge.glb)
	palette = {},                 -- forge.json "palette"
	faceAssetId = 0,              -- species face decal image, 0 for none
	faceHeight = 0.60,            -- species file face.y
	faceSize = 1.15,              -- decal plate edge in studs
	faceBone = "Head",
	studsPerTile = 0.5,
	noStud = {},                  -- palette keys that stay smooth
	-- Same pairs as `parents` in the species file. Each bone pivots at the point of its own
	-- pieces that is nearest its parent's pieces.
	-- List parents before children. The root body bone is not listed and does not move.
	joints = {
		{ bone = "Head", parent = "Body" },
		{ bone = "EarL", parent = "Head" }, { bone = "EarR", parent = "Head" },
		{ bone = "WingL", parent = "Body" }, { bone = "WingR", parent = "Body" },
		{ bone = "WristL", parent = "WingL" }, { bone = "WristR", parent = "WingR" },
	},
	alignBone = "Body",           -- forged pieces of this bone are centred on the old art of this bone
	-- Optional: forge.json "joints_fraction" (from Tripo's rig). Bone name -> { x, y, z } as fractions
	-- of the whole model's bounds. When a bone is listed here its joint goes exactly there.
	-- Bones not listed fall back to the nearest-point rule above.
	jointFractions = {},
}
local STUD_MAPS = { color = 134192331109422, normal = 86077201186558, roughness = 105908395125432 }

local MS = game:GetService("MaterialService")
local variantName = "PetStud"
local mv = MS:FindFirstChild(variantName)
if not mv then
	mv = Instance.new("MaterialVariant"); mv.Name = variantName; mv.BaseMaterial = Enum.Material.Plastic
	mv.ColorMap = "rbxassetid://" .. STUD_MAPS.color; mv.NormalMap = "rbxassetid://" .. STUD_MAPS.normal
	mv.RoughnessMap = "rbxassetid://" .. STUD_MAPS.roughness
	mv.MaterialPattern = Enum.MaterialPattern.Regular; mv.Parent = MS
end
mv.StudsPerTile = CONFIG.studsPerTile

local rig = game.ReplicatedStorage:FindFirstChild(CONFIG.rig)
assert(rig and rig.PrimaryPart, "rig template not found: " .. CONFIG.rig)
local bones = {}
for _, d in rig.PrimaryPart:GetDescendants() do if d:IsA("Bone") then bones[d.Name] = d end end

local function bounds(parts)
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, p in parts do
		if p.Name ~= "FacePlate" then
			local c, h = p.Position, p.Size / 2
			lo = lo:Min(c - h); hi = hi:Max(c + h)
		end
	end
	return lo, hi
end

-- Old art: where the body sat, and which way the rig faces.
local oldArt = rig:FindFirstChild("BlockArt")
assert(oldArt, "rig has no BlockArt folder")
local oldLo, oldHi = bounds(oldArt[CONFIG.alignBone]:GetChildren())
local oldCentre = (oldLo + oldHi) / 2

-- Load the forged pieces, scale to studs and turn to the rig's facing (-Z forward in the rig's own frame).
local loaded = game:GetService("InsertService"):LoadAsset(CONFIG.assetId)
local temp = Instance.new("Model")
for _, d in loaded:GetDescendants() do if d:IsA("MeshPart") then d.Parent = temp end end
loaded:Destroy()
temp.Parent = workspace
temp:ScaleTo(1 / 0.28)
-- Whole-model bounds in the importer's frame, before turning: joint fractions are measured in it.
local impLo, impHi = Vector3.one * math.huge, Vector3.one * -math.huge
for _, p in temp:GetChildren() do
	impLo = impLo:Min(p.Position - p.Size / 2); impHi = impHi:Max(p.Position + p.Size / 2)
end
local rigFacing = rig:GetPivot().LookVector
local turn = CFrame.lookAt(Vector3.zero, -rigFacing)   -- the importer leaves the muzzle toward +Z
local groups = {}
for _, p in temp:GetChildren() do
	p.CFrame = turn * p.CFrame
	local bone, key = p.Name:match("^(.-)__(%w+)$")
	if CONFIG.swapLimbSides and (bone:match("^Front[LR]$") or bone:match("^Hind[LR]$")) then
		bone = bone:sub(1, -2) .. (if bone:sub(-1) == "L" then "R" else "L")
		p.Name = bone .. "__" .. key
	end
	if p.Name == CONFIG.paintedPiece then
		assert(p.TextureID ~= "" or p:FindFirstChildOfClass("SurfaceAppearance"), "Missing painted face texture")
		key = "paintedFace"
		p.Name = bone .. "__" .. key
	end
	assert(bones[bone], "forged piece names a bone the rig does not have: " .. tostring(bone))
	groups[bone] = groups[bone] or {}
	table.insert(groups[bone], p)
	p.Color = Color3.fromHex(CONFIG.palette[key] or "ff00ff")
	p.Material = Enum.Material.Plastic
	if CONFIG.twoSidedPieces and CONFIG.twoSidedPieces[p.Name] then
		p.DoubleSided = true
	end
	p.MaterialVariant = if CONFIG.noStud[key] then "" else variantName
	if key == "paintedFace" then
		p.Color = Color3.new(1, 1, 1)
		p.MaterialVariant = ""
	end
	p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false; p.Massless = true
end
local newLo, newHi = bounds(groups[CONFIG.alignBone])
local shift = oldCentre - (newLo + newHi) / 2
if CONFIG.floorAligned then
	local base = Vector3.new((impLo.X + impHi.X) / 2, impLo.Y, (impLo.Z + impHi.Z) / 2)
	shift = rig:GetPivot().Position - turn * base
end
for _, parts in groups do for _, p in parts do p.Position += shift end end

-- Move each bone to its forged joint. Orientation is kept, so the pose code's axes still hold.
local report = {}
for _, joint in CONFIG.joints do
	local own, parent = groups[joint.bone], groups[joint.parent]
	if own and parent then
		local lo, hi = bounds(own)
		local plo, phi = bounds(parent)
		local target = (plo + phi) / 2
		local point = Vector3.new(math.clamp(target.X, lo.X, hi.X), math.clamp(target.Y, lo.Y, hi.Y), math.clamp(target.Z, lo.Z, hi.Z))
		local frac = CONFIG.jointFractions[joint.bone]
		if frac then
			-- The importer may mirror x and flips z, so try both readings of x and z and keep the
			-- one that lands nearest this bone's own pieces.
			local best, bestDist
			for _, fx in { frac[1], 1 - frac[1] } do
				for _, fz in { frac[3], 1 - frac[3] } do
					local imp = impLo + Vector3.new(fx, frac[2], fz) * (impHi - impLo)
					local world = turn * imp + shift
					local clamped = Vector3.new(math.clamp(world.X, lo.X, hi.X), math.clamp(world.Y, lo.Y, hi.Y), math.clamp(world.Z, lo.Z, hi.Z))
					local dist = (world - clamped).Magnitude + (world - (lo + hi) / 2).Magnitude * 0.01
					if not bestDist or dist < bestDist then best, bestDist = world, dist end
				end
			end
			point = best
		end
		local bone = bones[joint.bone]
		local before = bone.WorldPosition
		local authored = CONFIG.jointPositions and CONFIG.jointPositions[joint.bone]
		if authored then point = rig:GetPivot():PointToWorldSpace(Vector3.new(table.unpack(authored))) end
		bone.WorldCFrame = bone.WorldCFrame.Rotation + point
		table.insert(report, ("%s moved %.2f"):format(joint.bone, (point - before).Magnitude))
	end
end

for name, position in CONFIG.socketPositions or {} do
	local socket = assert(bones[name], "Missing socket " .. name)
	socket.WorldCFrame = socket.WorldCFrame.Rotation + rig:GetPivot():PointToWorldSpace(Vector3.new(table.unpack(position)))
end

-- Replace the art. The old art is kept in ServerStorage of this private copy for comparison.
oldArt.Name = CONFIG.rig .. "_BlockArtBefore"; oldArt.Parent = game.ServerStorage
local art = Instance.new("Folder"); art.Name = "BlockArt"
for bone, parts in groups do
	local folder = Instance.new("Folder"); folder.Name = bone
	for _, p in parts do p.Parent = folder end
	folder.Parent = art
end
art.Parent = rig
temp:Destroy()

-- Cover the interior exposed between the rigid leg pieces at full stride.
local belly = CONFIG.bellyLining
if belly then
	local lining = Instance.new("Part")
	lining.Name = "BellyLining"
	lining.Shape = Enum.PartType.Ball
	lining.Size = Vector3.new(table.unpack(belly.size))
	lining.CFrame = rig:GetPivot() * CFrame.new(Vector3.new(table.unpack(belly.center)))
	lining.Color = Color3.fromHex(CONFIG.palette[belly.color])
	lining.Material = Enum.Material.Plastic
	lining.MaterialVariant = variantName
	lining.Anchored, lining.Massless = true, true
	lining.CanCollide, lining.CanTouch, lining.CanQuery = false, false, false
	lining.Parent = art.Body
end

if CONFIG.faceAssetId ~= 0 and not art[CONFIG.faceBone]:FindFirstChild("Head__paintedFace") then
	local all = {}
	for _, parts in groups do for _, p in parts do table.insert(all, p) end end
	local lo, hi = bounds(all)
	local y = lo.Y + CONFIG.faceHeight * (hi.Y - lo.Y)
	-- The art sits in ReplicatedStorage, so find the head front from its piece bounds instead of a raycast.
	local hlo, hhi = bounds(groups[CONFIG.faceBone])
	local front = if rigFacing.Z < 0 then hlo.Z else hhi.Z
	local plate = Instance.new("Part"); plate.Name = "FacePlate"; plate.Anchored = true
	plate.CanCollide = false; plate.CanTouch = false; plate.CanQuery = false
	plate.Transparency = 1; plate.Size = Vector3.new(CONFIG.faceSize, CONFIG.faceSize, 0.04)
	plate.CFrame = CFrame.lookAt(Vector3.new((hlo.X + hhi.X) / 2, y, front + rigFacing.Z * 0.02), Vector3.new((hlo.X + hhi.X) / 2, y, front + rigFacing.Z * 5))
	if CONFIG.facePosition then plate.CFrame = rig:GetPivot() * CFrame.new(Vector3.new(table.unpack(CONFIG.facePosition))) end
	local decal = Instance.new("Decal"); decal.Name = "FacePainting"; decal.Face = Enum.NormalId.Front
	decal.Texture = "rbxassetid://" .. CONFIG.faceAssetId; decal.Parent = plate
	plate.Parent = art[CONFIG.faceBone]
end
return CONFIG.rig .. " bound: " .. table.concat(report, ", ")
