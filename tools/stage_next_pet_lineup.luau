-- Stage the native models in the open project place without changing the play route.
return function(models)
	local Players = game:GetService("Players")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local names = require(ReplicatedStorage.Shared.Pets.Names)
	local stage = Instance.new("Model")
	stage.Name = "Pet Lineup S04-S13"
	stage.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local pets = Instance.new("Folder")
	pets.Name = "Ten Pets"
	pets.Parent = stage
	local set = Instance.new("Folder")
	set.Name = "Review Stage"
	set.Parent = stage
	local origin = Vector3.new(-680, 120, 260)
	local entries = {
		{ "S04", -26, 3.3, 4, "Common", -6 },
		{ "S05", -15, 3.3, 4, "Uncommon", 12 },
		{ "S06", -5, 3.3, 4, "Uncommon", -8 },
		{ "S09", 10, 3.3, 4, "Rare", 12 },
		{ "S13", 23, 3.3, 4, "Epic", -9 },
		{ "S07", -26, 0, -8, "Uncommon", -14 },
		{ "S08", -15, 0, -8, "Uncommon", 12 },
		{ "S10", -5, 0, -8, "Rare", -10 },
		{ "S11", 10, 0, -8, "Rare", 3 },
		{ "S12", 23, 0, -8, "Rare", 12 },
	}
	local colors = { Common = "DDE5E9", Uncommon = "9ED4B4", Rare = "93C9ED", Epic = "CCA7E3" }

	local function setPiece(name, offset, size, hex, collidable)
		local p = Instance.new("Part")
		p.Name = name
		p.Position = origin + offset
		p.Size = size
		p.Color = Color3.fromHex(hex)
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = true
		p.CanCollide = collidable == true
		p.CanTouch = false
		p.CanQuery = collidable == true
		p.Parent = set
		return p
	end

	local function text(gui, value, font, ink, pos, size)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position, label.Size = pos, size
		label.Text = value
		label.Font = font
		label.TextColor3 = Color3.fromHex(ink)
		label.TextScaled = true
		label.Parent = gui
	end

	local function plaque(housing, title, subtitle, color)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 66
		gui.LightInfluence = 0
		gui.MaxDistance = 105
		gui.Parent = housing
		text(gui, title, Enum.Font.GothamBold, "F4F7FA", UDim2.fromScale(0.035, 0.08), UDim2.fromScale(0.93, 0.49))
		text(gui, subtitle, Enum.Font.GothamMedium, color, UDim2.fromScale(0.03, 0.57), UDim2.fromScale(0.94, 0.27))
	end

	setPiece("Studio Floor", Vector3.new(1, -1.3, -18), Vector3.new(142, 0.38, 102), "ADB9C5", true)
	setPiece("Deck", Vector3.new(1, -0.55, 0), Vector3.new(63, 1.1, 31), "A3A9B6", true)
	setPiece("Rear Terrace", Vector3.new(1, 1.95, 6), Vector3.new(63, 3.9, 15), "9EA9B8", true)
	setPiece("Rear Terrace Edge", Vector3.new(1, 3.77, -1.53), Vector3.new(63, 0.22, 0.14), "E2D3BC", false)
	setPiece("Backdrop", Vector3.new(1, 17, 14), Vector3.new(142, 36, 1), "A7BCCB", true)
	setPiece("Backdrop Footer", Vector3.new(1, 4.7, 13.47), Vector3.new(142, 1.6, 0.16), "8EA3B4", false)
	setPiece("Deck Edge", Vector3.new(1, -0.28, -15.5), Vector3.new(63, 0.3, 0.18), "DBC7AB", false)
	for _, entry in ipairs(entries) do
		local id, x, y, z, rarity, yaw = table.unpack(entry)
		x = -x
		y = if y > 0 then y + 0.6 else y
		local pet
		for _, candidate in ipairs(models:GetChildren()) do
			if candidate:GetAttribute("SpeciesId") == id then
				pet = candidate:Clone()
				break
			end
		end
		assert(pet, id .. " was absent from the built set")
		local name = assert(names[id], id .. " is missing a display name")
		pet.Name = id .. " " .. name
		pet:SetAttribute("DisplayName", name)
		local platform = setPiece(id .. " Plinth", Vector3.new(x, y + 0.20, z), Vector3.new(9.25, 0.40, 9.45), "CAD0D7", true)
		local strip = setPiece(id .. " Rarity Strip", Vector3.new(x, y + 0.44, z - 4.40), Vector3.new(8.72, 0.08, 0.17), colors[rarity])
		strip.CastShadow = false
		local marker = setPiece(id .. " Name", Vector3.new(x, y + 0.35, z - 4.81), Vector3.new(8.9, 1.10, 0.17), "263645")
		plaque(marker, name, id .. "  /  " .. string.upper(rarity), colors[rarity])
		local rootPoint = platform.Position + Vector3.new(0, platform.Size.Y / 2 - pet:GetAttribute("GroundOffset"), 0)
		pet:PivotTo(CFrame.new(rootPoint) * CFrame.Angles(0, math.rad(yaw), 0))
		pet.Parent = pets
	end

	local description = Instance.new("HumanoidDescription")
	for _, field in ipairs({ "HeadColor", "LeftArmColor", "RightArmColor", "TorsoColor", "LeftLegColor", "RightLegColor" }) do
		description[field] = Color3.fromHex("F0ECE3")
	end
	local avatar = Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	description:Destroy()
	avatar.Name = "Human Avatar Scale Reference"
	avatar.PrimaryPart = avatar:FindFirstChild("HumanoidRootPart")
	local humanoid = avatar:FindFirstChildOfClass("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	for _, obj in ipairs(avatar:GetDescendants()) do
		if obj:IsA("BasePart") then
			obj.Anchored = true
			obj.CanCollide = false
			obj.CanTouch = false
			obj.CanQuery = false
		end
	end
	local box, size = avatar:GetBoundingBox()
	avatar:ScaleTo(avatar:GetScale() * 5.51 / size.Y)
	box, size = avatar:GetBoundingBox()
	local rootHeight = avatar:GetPivot().Position.Y - (box.Position.Y - size.Y / 2)
	local avatarBase = setPiece("Avatar Plinth", Vector3.new(-2.4, 0.2, -8), Vector3.new(4.4, 0.4, 5.6), "B9C2CD", true)
	avatar:PivotTo(CFrame.new(avatarBase.Position + Vector3.new(0, rootHeight + 0.2, 0)))
	avatar.Parent = stage
	local heightLabel = setPiece("Avatar Scale Label", Vector3.new(-2.4, 0.35, -11.01), Vector3.new(4.4, 1.10, 0.17), "263645")
	plaque(heightLabel, "AVATAR", string.format("%.2f STUDS", size.Y), "E3D0AF")

	local old = workspace:FindFirstChild(stage.Name)
	if old then
		old:Destroy()
	end
	stage.Parent = workspace
	local camera = workspace.CurrentCamera
	local look = origin + Vector3.new(1, 3.5, -0.5)
	local cam = origin + Vector3.new(1, 20.8, -51)
	camera.FieldOfView = 43
	camera.CFrame = CFrame.lookAt(cam, look)
	camera.Focus = CFrame.new(look)
	stage:SetAttribute("CameraPosition", cam)
	stage:SetAttribute("CameraTarget", look)
	return stage
end
