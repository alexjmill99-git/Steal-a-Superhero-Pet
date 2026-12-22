--!nonstrict
-- Cinder Works · B. Client dressing only. Local +Z is the route.
local C, A, V = CFrame.new, CFrame.Angles, Vector3.new
local pi = math.pi
local gold, red, iron, slate, steel, copper = "D49644", "712A31", "393445", "504753", "756979", "BD643F"
local sides = { -1, 1 }
local Room = {}
local inlay = require(script.Parent:WaitForChild("FloorInlay"))
local function part(m, n, f, w, h, d, c, kind)
	local p = Instance.new(kind or "Part")
	p.Name = n
	p.Size = V(w, h, d)
	p.CFrame = f
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Color = Color3.fromHex(c)
	p.Material = if c == gold or c == copper or c == steel then Enum.Material.Metal else Enum.Material.SmoothPlastic
	p.Parent = m
	return p
end
local function prop(m, kit, key, f, k)
	local p = kit[key]:Clone()
	-- Native substitutes use blocks for the round rods and tapered flames.
	-- Fit the crossed braces and give alternate flame tongues their own depth.
	for _, block in p:GetChildren() do
		if not block:IsA("Part") or block.Shape ~= Enum.PartType.Block then
			continue
		end
		local size, pos = block.Size, block.Position
		if key == "BlastDoor" and size.Y > 60 and block.CFrame.UpVector.X > 0 then
			block.Size += V(0, 0, 1)
		elseif key == "Gantry" and size.X == 5 and pos.Y == 52 then
			block.Size += V(0, 0.5, 1)
		elseif (key == "Gantry" or key == "BlastDoor") and size.X == 3 and size.Y == 56 then
			block.Size -= V(0, 2, 0)
		elseif key == "Gantry" and size.Y == 13 then
			block.CFrame += V(0, 0, 0.65)
		elseif (key == "Gantry" and size.X == 52 and size.Y == 5) or (key == "BlastDoor" and size.Y == 3) then
			block.Size -= V(0.6, 0, 0)
		elseif key == "Forge" and size.X == 16 and size.Y == 1 then
			block.Size += V(2, 0, 0.8)
		elseif
			(key == "Hoist" and size.Y == 18)
			or (key == "Forge" and math.abs(pos.Z - 6.54) < 0.01 and math.round(pos.X / 1.61) % 2 == 0)
		then
			block.Size += V(0, 0, 0.4)
		end
	end
	p:ScaleTo(k)
	p:PivotTo(f)
	p.Parent = m
end
local function needle(m, f, w, h, c)
	for _, s in sides do
		part(m, "Slope", f * C(w * s / 4, 0, 0) * A(0, s * pi / 2, 0), 3, h, w / 2, c, "WedgePart")
	end
end
local assets = {
	CinderFurnaceStack = 83046848461023,
	CinderVentHousing = 127958896184693,
	CinderBandedPier = 84056082273752,
}
-- Standalone shells only. Leave the original zone's hulls and audio behind.
local function casting(m, key, f, k)
	local p = part(m, key, f, 1, 1, 1, "FFFFFF")
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = "rbxassetid://" .. assets[key]
	mesh.TextureId = "rbxassetid://128400827875496"
	mesh.Scale = V(k, k, k)
	mesh.Parent = p
end
local function heat(m, f, w, h, d, range)
	local p = part(m, "Firebox", f, w, h, d, "FFAC44")
	p.Material = Enum.Material.Neon
	if range then
		local l = Instance.new("PointLight")
		l.Color = Color3.fromHex("FF862E")
		l.Range = range
		l.Brightness = 1.75
		l.Parent = p
	end
end
-- Side windows only. The two end walls leave the 32 stud gap clear.
local function vista(m, o, kit, r, h, n, sign)
	local f = o * A(0, -sign * pi / 2, 0) * C(0, 0, -r)
	local span = 2 * r / n
	local sky = part(m, "Afterglow", f * C(0, h * 0.5, -43), 2 * r + 110, h + 18, 1, "F29A7C")
	sky.Material = Enum.Material.Neon
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.CanvasSize = Vector2.new(64, 128)
	gui.LightInfluence = 0
	gui.ZOffset = -2000 -- backdrop: sort behind the portals, signs and packs in front of it
	gui.Parent = sky
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.fromHex("515DC6"), Color3.fromHex("FFBB76"))
	gradient.Parent = frame
	part(m, "Haze", f * C(0, 5, -38), 2 * r + 80, 20, 5, "897396")
	for i = -n - 1, n + 1 do
		local t = (i * 7 + 13 * sign) % 11
		local y = 26 + t * 1.7
		local peak = f * C(i * span * 0.54, 0, -37 - (i % 2) * 1.6)
		needle(m, peak * C(0, y / 2, 0), 55, y, "977C9C")
		needle(m, peak * C(13, 10 + t * 0.6, 5), 41, 21 + 1.2 * t, "64577D")
		part(m, "Cloud", peak * C(2, 38 + t * 1.35, 1), 25, 2.6, 4, "F9B2A0")
		part(m, "Cloud", peak * C(-6, 40 + t * 1.35, 1.8), 10, 3.3, 4, "FFD0AD")
	end
	for j = 1, n do
		local bay = f * C((j - (n + 1) / 2) * span, 0, 0)
		local jamb = if j == 1 then 2 elseif j == n then -2 else 0
		local frameAt = bay * C(jamb, 0, 0)
		local run = span - 2 * math.abs(jamb)
		prop(m, kit, "Gantry", bay * C(0, 3, 0), span / 54.5)
		part(m, "Lintel", frameAt * C(0, (h + 54) / 2, 0), run, h - 54, 4, iron)
		part(m, "Sill", frameAt * C(0, 3.7, 0), run, 7.4, 8, slate)
		part(m, "Cap", frameAt * C(0, 8, 0), run, 1.2, 9, steel)
		local s = if j % 2 == 0 then 1 else -1
		local hill = bay * C(s * 12, 0, -27 - s * 1.6)
		needle(m, hill * C(0, 16, 0), 52, 32, "544560")
		for _, a in sides do
			part(m, "Lava", hill * C(6 * a, 24, 1.65) * A(0, 0, a * 0.66), 1.35, 16, 0.4, "FF8250")
		end
		part(m, "Caldera", hill * C(0, 31, 0), 7, 2, 4, "FFAB4A")
		local quay = bay * C(-s * 11, 0, -17)
		part(m, "Quay", quay * C(0, 5, 0), 20, 10, 11, iron)
		part(m, "Cornice", quay * C(0, 10, 0), 22, 1.6, 12, red)
		prop(
			m,
			kit,
			"Hoist",
			quay * C(0, 10.5, 0) * A(0, if s == 1 then 0 else pi, 0),
			if j % 3 == 0 then 1.3 else 0.93
		)
		part(m, "Conduit", bay * C(0, 12, -12), span, 1.6, 1.6, copper)
		for _, x in sides do
			part(m, "Sleeve", bay * C(x * 17, 12, -12), 1.2, 2.6, 2.6, gold)
		end
		casting(m, "CinderBandedPier", bay * C(18, 10, -7), 1.1)
	end
end
local function truss(m, o, r, h)
	part(m, "Girder", o * C(0, h - 7, 0), r * 2, 8, 6, red)
	for _, s in sides do
		local f = o * C(s * r, 0, 0)
		part(m, "Column", f * C(0, h / 2, 0), 7, h, 8, red)
		part(m, "Web", f * C(0, h / 2, -4), 3.5, h - 1, 1, "532634")
		for _, y in { 4, 32, h - 9 } do
			part(m, "Band", f * C(0, y, 0), 9, 3, 10, steel)
			for _, a in sides do
				part(m, "Bolt", f * C(a * 2.7, y, -5), 1, 1, 1, gold)
			end
		end
		part(m, "Knee", f * C(-s * 16, h - 21, 0) * A(0, 0, -s * pi / 4), 44, 5, 5, red)
		local at = f * C(-s * 24, h - 39, 0)
		part(m, "Pendant", at * C(0, 16, 0), 1.3, 32, 1.3, iron)
		heat(m, at, 4, 7, 4, 38)
		for _, y in sides do
			part(m, "Cage", at * C(0, 4 * y, 0), 6, 1.2, 6, gold)
		end
	end
end
local function forge(m, kit, f, k)
	prop(m, kit, "Forge", f, k)
	heat(m, f * C(0, 5 * k, 8 * k), 11 * k, 1.25 * k, 2.5 * k, 40)
	for _, s in sides do
		local g = f * C(15 * s * k, 0, 0)
		casting(m, "CinderVentHousing", g * C(0, 3.5, 0), 1)
		part(m, "Fuel", g * C(0, 2, 5), 6, 4, 4, iron)
		for _, x in sides do
			part(m, "Strap", g * C(2 * x, 2, 5), 0.5, 4.3, 4.4, copper)
		end
	end
end
local function station(m, kit, o, mark, i, reserve)
	local p = o:PointToObjectSpace(mark.WorldPosition)
	local s = math.sign(p.X)
	local bay = Instance.new("Model")
	bay.Name = "FiringBay" .. i
	local f = o * C(110 * s, 0, p.Z) * A(0, -s * pi / 2, 0)
	forge(bay, kit, f, if i == 3 then 1.48 else 1.22)
	if i % 2 == 1 then
		casting(bay, "CinderFurnaceStack", f * C(-22, 24, -12), 0.86)
	else
		prop(bay, kit, "Hoist", f * C(21, 0, -11) * A(0, pi, 0), 1.65)
	end
	reserve(p.X + s * 3.5, p.Z, 20.5, 13)
	local pad = o * C(p.X, 0, p.Z)
	for _, a in sides do
		part(bay, "BayLine", pad * C(0, 0.05, 12 * a), 33, 0.1, 0.65, gold)
		for _, b in sides do
			part(bay, "Stop", pad * C(16 * b, 0.05, 8.8375 * a), 1, 0.1, 5.675, gold)
		end
	end
	for j = 1, i do
		part(bay, "Rank", pad * C(s * 20, 0.05, (j - (i + 1) / 2) * 3) * A(0, 0.42, 0), 6, 0.1, 1.6, slate)
	end
	bay.Parent = m
end
function Room.Build(parent, o, boss, kit, slab)
	local m = Instance.new("Model")
	m.Name = if boss then "BlastCourt" else "FoundryHall"
	m.WorldPivot = o
	local r, h, n = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local w, d = slab.Size.X, slab.Size.Z
	local reserve, finish = inlay(part, m, o, slab, "Brass", gold, 16, 0.09, "504754")
	for _, s in sides do
		vista(m, o, kit, r, h, n, s)
		local wall = o * C(0, 0, s * (r - 2)) * A(0, if s == 1 then pi else 0, 0)
		part(m, "End", wall * C(0, h / 2, 0), 2 * r, h, 4, iron)
		for j = -3, 3 do
			part(m, "Pier", wall * C(j * 40, h / 2, 3), 6, h - 1, 6, red)
			part(m, "Skin", wall * C(j * 40, h * 0.5, 2), 34, h - 12, 3, slate)
		end
		prop(m, kit, "BlastDoor", wall * C(0, 0, if boss then 17 else 12), if boss then 1.48 else 1.3)
		for _, a in sides do
			local post = wall * C(a * (if boss then 63 else 57), 0, 20)
			part(m, "RivetColumn", post * C(0, h / 2, 0), 8, h, 11, red)
			for j = 1, 3 do
				local at = post * C(0, j * 19, 5)
				part(m, "Housing", at, 6, 15, 2, iron)
				heat(m, at * C(0, 0, 1.2), 2, 11, 1, 28)
			end
			forge(m, kit, wall * C(a * (if boss then 85 else 94), 0, 28), 1.22)
		end
		part(m, "Verge", o * C(s * (r + w / 2) / 2, -0.49, 0), r - w / 2, 0.65, 2 * r, slate)
		part(m, "Verge", o * C(0, -0.49, s * (r + d / 2) / 2), w, 0.65, r - d / 2, slate)
		for i = -4, 4 do
			local g = o * C(s * (w / 2 - 1.5), 0.16, d * i / 9)
			part(m, "Rivet", g, 0.52, 0.08, 0.52, iron)
		end
		part(m, "Skylight", o * C(s * 15, h - 0.42, 0), 14, 0.45, 2 * r - 8, "ADABB9")
		part(m, "Track", o * C(s * 24, h - 1, 0), 3, 2, 2 * r - 8, steel)
	end
	for j = -2, 2 do
		truss(m, o * C(0, 0, j * (if boss then 32 else 66)), if boss then 92 else 130, h)
	end
	if boss then
		for _, s in sides do
			forge(m, kit, o * C(76 * s, 0, 22) * A(0, -s * pi / 2, 0), 1.23)
			casting(m, "CinderFurnaceStack", o * C(85 * s, 26, -20) * A(0, -s * pi / 2, 0), 0.94)
		end
	else
		for i = 1, 5 do
			station(m, kit, o, slab["Pack" .. i], i, reserve)
		end
	end
	finish()
	m.Parent = parent
end
return Room
