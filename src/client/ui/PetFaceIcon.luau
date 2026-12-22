-- Live pet face for the HUD team strip: a ViewportFrame holding a copy of the player's own follower,
-- framed on its head. No per-pet art. The head "moves" by orbiting the camera around the head point,
-- so every rig kind (atlas, native template, skinned Tripo rig) animates the same way and no part is
-- moved after the copy is made. Plan: reference-analysis/build/production/pet-team-hud-plan.md.
local Players = game:GetService("Players")

local Face = {}
Face.__index = Face

local FOV = 30
local STRIP = { "BillboardGui", "SurfaceGui", "ParticleEmitter", "Beam", "Trail", "Highlight", "Sound", "PointLight", "SpotLight", "SurfaceLight", "LuaSourceContainer" }

local function follower(species)
	local folder = workspace:FindFirstChild("EchowingCompanions")
	local userId = Players.LocalPlayer.UserId
	if not folder then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("SpeciesId") == species and model:GetAttribute("OwnerUserId") == userId then
			return model
		end
	end
	return nil
end

-- Head point and radius in the copy's own space.
local function headOf(model)
	local pivot = model:GetPivot()
	local extents = model:GetExtentsSize()
	local largest = math.max(extents.X, extents.Y, extents.Z)
	local point, radius
	local aim = model:FindFirstChild("PortraitAim", true)
	if aim and aim:IsA("Attachment") then
		point = aim.WorldPosition
	end
	local art = model:FindFirstChild("BlockArt")
	local pieces = art and art:FindFirstChild("Head")
	if pieces then
		local low, high
		for _, part in pieces:GetChildren() do
			if part:IsA("BasePart") then
				local p = part.Position
				local half = part.Size.Magnitude * 0.5
				low = if low then low:Min(p - Vector3.one * half) else p - Vector3.one * half
				high = if high then high:Max(p + Vector3.one * half) else p + Vector3.one * half
			end
		end
		if low then
			point = point or (low + high) * 0.5
			radius = math.min((high - low).Magnitude * 0.3, largest * 0.4)
		end
	end
	if not point then
		for _, item in model:GetDescendants() do
			if item.Name == "Head" and (item:IsA("Bone") or item:IsA("Attachment")) then
				point = item.WorldPosition
				break
			elseif item.Name == "Head" and item:IsA("BasePart") then
				point = item.Position
				break
			end
		end
	end
	if not point then
		point = pivot.Position + pivot.LookVector * extents.Z * 0.3 + pivot.UpVector * extents.Y * 0.2
	end
	return point, radius or largest * 0.24, pivot
end

function Face.new(viewport, seed)
	local self = setmetatable({}, Face)
	self.viewport = viewport
	self.seed = seed or 0
	self.camera = Instance.new("Camera")
	self.camera.FieldOfView = FOV
	self.camera.Parent = viewport
	viewport.CurrentCamera = self.camera
	self.world = Instance.new("WorldModel")
	self.world.Parent = viewport
	self.punch = 0
	return self
end

-- Copies the live follower of `species`. Returns false while that follower is not in the world yet.
function Face:Load(species)
	if self.species == species and self.model then
		return true
	end
	local source = follower(species)
	if not source then
		return false
	end
	local wasArchivable = source.Archivable
	source.Archivable = true
	local copy = source:Clone()
	source.Archivable = wasArchivable
	if not copy then
		return false
	end
	for _, item in copy:GetDescendants() do
		for _, class in STRIP do
			if item:IsA(class) then
				item:Destroy()
				break
			end
		end
	end
	for _, item in copy:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.LocalTransparencyModifier = 0
		end
	end
	if self.model then
		self.model:Destroy()
	end
	copy.Parent = self.world
	self.model, self.species = copy, species
	self.point, self.radius, self.pivot = headOf(copy)
	-- Centre the eyes and muzzle inside the portrait aperture.
	local offset = ({ S01 = -0.36, S02 = -0.26, S03 = 0.08, S04 = 0.04, S05 = 0.08 })[species] or 0
	self.point += self.pivot.UpVector * self.radius * offset
	self:Step(0, "idle", 0)
	return true
end

function Face:Clear()
	if self.model then
		self.model:Destroy()
	end
	self.model, self.species = nil, nil
end

-- mode: "idle" | "next" | "windup" | "release" | "down" | "still". `alpha` runs 0-1 through wind-up or release.
function Face:Step(t, mode, alpha)
	if not self.model then
		return
	end
	local pivot = self.pivot
	local yaw, pitch, roll, zoom = 0.14, 0.04, 0, 1
	local phase = self.seed * 1.7
	if mode == "idle" then
		yaw += 0.055 * math.sin(t * 0.9 + phase)
		pitch += 0.04 * math.sin(t * 0.63 + phase * 2)
		roll = 0.03 * math.sin(t * 0.47 + phase)
		zoom = 1 + 0.02 * math.sin(t * 1.4 + phase)
	elseif mode == "next" then
		yaw += 0.05 * math.sin(t * 2.2 + phase)
		pitch -= 0.08
		zoom = 0.94
	elseif mode == "windup" then
		yaw = 0.14 - 0.12 * alpha
		pitch += 0.16 * alpha
		zoom = 1 + 0.14 * alpha
		roll = 0.02 * math.sin(t * 31) * alpha
	elseif mode == "release" then
		local out = 1 - alpha
		yaw = 0.02 + 0.12 * alpha
		pitch -= 0.10 * out
		zoom = 1 - 0.22 * out * out
	elseif mode == "down" then
		pitch = 0.42
		roll = 0.22
		zoom = 1.08
	end
	local distance = self.radius * 0.89 / math.tan(math.rad(FOV * 0.5)) * zoom
	local direction = (CFrame.fromAxisAngle(pivot.UpVector, yaw) * CFrame.fromAxisAngle(pivot.RightVector, -pitch)):VectorToWorldSpace(pivot.LookVector)
	local eye = self.point + direction * distance
	self.camera.CFrame = CFrame.lookAt(eye, self.point, pivot.UpVector) * CFrame.Angles(0, 0, roll)
end

function Face:Destroy()
	self:Clear()
	self.world:Destroy()
	self.camera:Destroy()
end

return Face
