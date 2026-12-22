-- Studio Edit migration. Install once on WorldReview.Hub.FieldEntrance.
-- The original art stays server-only for exact rollback. Preserve the travel
-- origin and the 38 x 33 opening used by TowerService and tutorial waypoints.
return function(target)
	local storage = game:GetService("ServerStorage")
	local old = target.BrickYardEntrance
	assert(old:IsA("MeshPart") and old.MeshId == "rbxassetid://83204762567781", "Unexpected hub arch")
	assert(
		not storage:FindFirstChild("ArchivedYardGate") and not target:FindFirstChild("ClockVault"),
		"Vault already installed"
	)
	local removed = { old, target.Destination }
	for _, side in { -1, 1 } do
		for i = 0, 2 do
			local bulb = target:FindFirstChild("GateLight" .. side .. "_" .. i)
			assert(bulb, "Incomplete legacy lighting")
			table.insert(removed, bulb)
		end
	end

	local V, C, R = Vector3.new, CFrame.new, CFrame.Angles
	local base = C(old.Position - V(0, 20.5, 0))
	local vault = Instance.new("Model")
	vault.Name = "ClockVault"
	vault.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local metal = Enum.Material.Metal
	local navy, blue, ink = "1B3357", "365378", "101F3A"
	local bronze, gold, cream, white = "995023", "F5AF34", "FFE19B", "FFF3D0"
	local function piece(name, frame, w, h, d, hex, mat)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.Size = V(w, h, d)
		p.CFrame = base * frame
		p.Color = Color3.fromHex(hex)
		p.Material = mat or Enum.Material.SmoothPlastic
		p.CastShadow = false
		p.Parent = vault
		return p
	end
	local function light(p, color, brightness, radius)
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromHex(color)
		glow.Brightness, glow.Range, glow.Shadows = brightness, radius, false
		glow.Parent = p
	end
	local function wheel(name, frame, radius, depth, hex, mat)
		local p = piece(name, frame * R(0, math.pi / 2, 0), depth, 2 * radius, 2 * radius, hex, mat)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	-- A dark return behind the reveal seals both diagonal sightlines.
	local anchor = piece("BrickYardEntrance", C(0, 20.5, 0), 38, 33, 1, navy)
	anchor.Transparency = 1
	anchor.Parent = nil
	piece("Return", C(0, 25.5, 8), 91, 51, 11, navy)
	piece("Panel", C(0, 25.5, 1.65), 89, 51, 4.5, blue, metal)
	piece("Recess", C(0, 21.5, -0.8), 48, 43, 0.55, ink)
	-- Stop the character just behind the travel image so they stay in view.
	local stop = piece("Threshold", C(0, 16.5, -2.95), 38, 33, 0.5, ink)
	stop.Transparency = 1
	stop.CanQuery, stop.CanCollide = true, true
	local hub = C(0, 21.8, 0)
	wheel("Shadow", hub * C(0, 0, -1.1), 21.65, 0.5, navy)
	wheel("Outer rim", hub * C(0, 0, -1.55), 21.18, 0.55, bronze, metal)
	wheel("Bezel", hub * C(0, 0, -1.96), 20.78, 0.5, gold, metal)
	wheel("Hour band", hub * C(0, 0, -2.32), 19.8, 0.5, navy)
	wheel("Inner rim", hub * C(0, 0, -2.66), 18.2, 0.36, cream, metal)
	wheel("Throat", hub * C(0, 0, -2.94), 17.85, 0.32, ink)
	for i = 0, 47 do
		local major = i % 4 == 0
		local f = hub * R(0, 0, i * math.pi / 24) * C(0, 19, -2.65)
		piece("Index", f, major and 0.82 or 0.28, major and 1.44 or 0.68, 0.21, major and cream or gold, metal)
	end
	for _, side in { -1, 1 } do
		local x = side * 33.5
		piece("Wing", C(x, 22, 0), 20, 44, 3.5, navy, metal)
		piece("Porcelain", C(x, 22, -2), 16, 44, 1, white)
		piece("Inset", C(x, 22, -2.55), 12.5, 44, 1, blue, metal)
		piece("Flute", C(x, 22, -3.1), 8, 44, 1, navy)
		for _, edge in { -1, 1 } do
			piece("Reed", C(x + edge * 8.6, 22, -2.35), 1, 44, 1.4, gold, metal)
			piece("Filet", C(x + edge * 4.9, 22, -3.08), 0.38, 44, 0.64, gold, metal)
		end
		for _, y in { 4, 40 } do
			piece("Cap", C(x, y, -1.95), 20, 8, 4.9, navy, metal)
			piece("Lip", C(x, y, -4.5), 19.8, 1.3, 0.8, gold, metal)
			for _, d in { -1, 1 } do
				wheel("Pin", C(x + 7.6 * d, y + 2, -4.55), 0.53, 0.6, cream, metal)
			end
		end
		piece("Sconce", C(x, 22, -4), 6, 24, 2, gold, metal)
		local lamp = piece("Glass", C(x, 22, -5.1), 4.5, 22, 0.42, "FFDD88", Enum.Material.Neon)
		light(lamp, "FFC469", 1.6, 16)
		for _, d in { -1, 1 } do
			piece("Guard", C(x, 22, -5.4) * R(0, 0, d * 0.22), 0.42, 22.6, 0.38, bronze, metal)
		end
	end
	piece("Coping", C(0, 47.5, 0), 89, 9, 5, navy, metal)
	piece("Cornice", C(0, 51, -3), 89, 1.05, 1.25, gold, metal)
	piece("Tablet", C(0, 46.7, -3), 54, 7.8, 1.6, gold, metal)
	local face = piece("Enamel", C(0, 46.7, -3.9), 53, 6.8, 0.6, ink)
	for _, s in { -1, 1 } do
		piece("Jewel", C(s * 24, 46.7, -4.24) * R(0, 0, math.pi / 4), 2.05, 2.05, 0.35, gold, metal)
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Destination"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(1060, 136)
	gui.MaxDistance = 330
	gui.LightInfluence = 0
	gui.Active = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.81, 0.84)
	label.Position = UDim2.fromScale(0.095, 0.08)
	label.Font = Enum.Font.GothamBlack
	label.Text = "CALIBRATION YARD"
	label.TextScaled = true
	label.TextColor3 = Color3.fromHex(white)
	label.BackgroundTransparency = 1
	label.Parent = gui
	gui.Parent = face

	local archive = Instance.new("Folder")
	archive.Name = "ArchivedYardGate"
	archive.Parent = storage
	for _, p in removed do
		p.Parent = archive
	end
	anchor.Parent = target
	vault.Parent = target
end
