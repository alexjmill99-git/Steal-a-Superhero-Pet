--!nonstrict
-- P09 · Meridian Reach. Local +Z follows the route. The gate, pack,
-- encounter and invisible movement limits belong to the shared Yard.
local C, A, V = CFrame.new, CFrame.Angles, Vector3.new
local pi = math.pi
local gold, navy, slate, bronze = "E9A13C", "292455", "493787", "AD6326"
local sides = { -1, 1 }
local Room = {}
local inlay = require(script.Parent:WaitForChild("FloorInlay"))
local function part(m, name, f, w, h, d, color)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = V(w, h, d)
	p.CFrame = f
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Color = Color3.fromHex(color)
	p.Material = if color == gold or color == bronze then Enum.Material.Metal else Enum.Material.SmoothPlastic
	p.Parent = m
	return p
end

local function prop(m, kit, key, f, scale)
	local p = kit[key]:Clone()
	p:ScaleTo(scale)
	p:PivotTo(f)
	p.Parent = m
	return p
end

-- Only the sky gradient is flat. The moon, domes, island shelves
-- and inside of each window have independent depth.
local function horizon(m, kit, f, r, h, n, front)
	local span = 2 * r / n
	local sky =
		part(m, "Sky", f * C(0, h / 2, -51), 2 * (r + 51) + (if front then 0.5 else -0.5), h + 35, 0.5, "85D1FD")
	sky.Material = Enum.Material.Neon
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.LightInfluence = 0
	gui.ZOffset = -2000 -- backdrop: sort behind the portals, signs and packs in front of it
	gui.CanvasSize = Vector2.new(64, 128)
	gui.Parent = sky
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.fromHex("5242C2"), Color3.fromHex("F6CEFF"))
	gradient.Parent = frame
	for j = -n, n do
		local a = (j * 13 + 29) % 7
		local g = f * C(j * span * 0.49, 0, -45 + 1.22 * a)
		local y = 5 + 1.9 * a + (if front then 0.57 else 0)
		part(m, "Cloud", g * C(0, y, 0), 33, 8, 7, "C8BFFB")
		part(m, "Cloud", g * C(3, y + 5, 0), 19, 5, 6, "F4E8FF")
		if j % 2 == 0 then
			local t = g * C(0, y + 6, 0)
			part(m, "Crag", t * C(0, 4, 0), 12, 17, 6.7, "8277BF")
			part(m, "Shelf", t * C(0, 12, 0), 19, 4, 11, "AB9DE8")
			part(m, "Spire", t * C(0, 19, 0), 6, 12, 7, "8074CF")
			part(m, "Tip", t * C(0, 27, 0), 1.3, 5, 1.3, "FFDA8D")
		end
		for k = 1, 4 do
			local p = part(m, "Star", g * C((k - 2) * 7, 33 + (k * 17 + a * 11) % 35, 2), 0.72, 0.72, 0.72, "FFEDCE")
			p.Material = Enum.Material.Neon
		end
	end
	local moon = part(m, "Moon", f * C(-span * 0.72, 46, -39), 16, 16, 16, "FFE0FB")
	moon.Shape = Enum.PartType.Ball
	for j = 1, n do
		local g = f * C((j - (n + 1) / 2) * span, 0, -19)
		local x = if j % 2 == 1 then -1 else 1
		prop(m, kit, "Dome", g * C(6 * x, 20 + 4 * x, 0) * A(0, -x * 0.61, 0), 0.83 + j * 0.026)
	end
end

local function gallery(m, kit, f, r, h, n, front)
	horizon(m, kit, f, r, h, n, front)
	local span = 2 * r / n
	local width = 2 * r + (if front then 7 else -7)
	part(m, "Sill", f * C(0, 4, 0), width, 8, 7, navy)
	part(m, "Coping", f * C(0, 8.6, 0), width, 1.2, 7, gold)
	part(m, "Wall", f * C(0, (h + 63) / 2, 0), width, h - 63, 7, slate)
	part(m, "StringCourse", f * C(0, 62, 0), width, 2, 7, gold)
	for i = 1, n do
		prop(m, kit, "Arcade", f * C((i - (n + 1) / 2) * span, 9.2, 0), if i == 1 or i == n then 0.92 else 0.99)
		if i < n then
			local at = f * C(span * i - r, 0, 0)
			part(m, "Pier", at * C(0, 35, 0), 10, 52, 8, slate)
			for _, y in { 14, 58 } do
				part(m, "Cap", at * C(0, y, 0), 11, 2.8, 10, gold)
			end
			part(m, "Bracket", at * C(0, 53.5, 7), 2, 2, 7, bronze)
			prop(m, kit, "Pennon", at * C(0, 39.3, 10), 1.42)
		end
	end
end

local function station(m, kit, o, mark, i, reserve)
	local p = o:PointToObjectSpace(mark.WorldPosition)
	local s = math.sign(p.X)
	local bay = Instance.new("Model")
	bay.Name = "Telescope" .. i
	local f = o * C(s * 104, 0, p.Z) * A(0, -s * pi / 2, 0)
	prop(bay, kit, "Scope", f, 1.34)
	for t = 1, i do
		local at = f * C((t - (i + 1) / 2) * 6.5, 0, -13)
		local h = 14 + 3.3 * t
		part(bay, "Pointer", at * C(0, h / 2, 0), 1.5, h, 1.5, bronze)
		part(bay, "Point", at * C(0, h + 1.5, 0) * A(0, 0, pi / 4), 3, 3, 1.6, gold)
	end
	reserve(p.X + s * 2, p.Z, 19, 13)
	local pad = o * C(p.X, 0, p.Z)
	for _, a in sides do
		part(bay, "Line", pad * C(0, 0.05, a * 12), 32, 0.1, 0.8, slate)
		for _, b in sides do
			part(bay, "Badge", pad * C(15 * b, 0.05, 9 * a), 2, 0.1, 5.2, gold)
		end
	end
	for j = 1, i do
		part(bay, "Rivet", pad * C(s * 19, 0.07, (j - (i + 1) / 2) * 3.8), 2, 0.14, 2, gold)
	end
	bay.Parent = m
end

-- The rotating cage hangs from a ceiling beam. Its lowest point is above
-- the tallest staged follower. Keep the moving parts outside queries.
local function suspend(m, kit, f, h, scale)
	local axle = part(m, "Bearing", f * C(0, (h + 6 * scale) / 2, 0), 2, h - 6 * scale, 2, gold)
	local rotor = prop(m, kit, "Orrery", f, scale)
	local light = Instance.new("PointLight")
	light.Range = 60
	light.Brightness = 1.8
	light.Color = Color3.fromHex("FFDA90")
	light.Parent = axle
	local run = game:GetService("RunService")
	if run:IsClient() then
		local phase = 0
		local spin = run.Heartbeat:Connect(function(dt)
			phase = (phase + dt * pi / 20) % (2 * pi)
			rotor:PivotTo(f * A(0, phase, 0))
		end)
		rotor.Destroying:Once(function()
			spin:Disconnect()
		end)
	end
end

function Room.Build(parent, o, boss, kit, slab)
	local m = Instance.new("Model")
	m.Name = if boss then "Planetarium" else "StarGallery"
	m.WorldPivot = o
	local r, h, n = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local w, d = slab.Size.X, slab.Size.Z
	local reserve, finish = inlay(part, m, o, slab, "Brass", gold, 12, 0.1, "827DA7")
	for _, s in sides do
		gallery(m, kit, o * A(0, -s * pi / 2, 0) * C(0, 0, -r), r, h, n, false)
		gallery(m, kit, o * C(0, 0, s * r) * A(0, if s == 1 then pi else 0, 0), r, h, n, true)
		part(m, "Skirt", o * C(s * (r + w / 2) / 2, -0.56, 0), r - w / 2, 0.7, 2 * r, navy)
		part(m, "Skirt", o * C(0, -0.56, s * (r + d / 2) / 2), w, 0.7, r - d / 2, navy)
		if boss then
			for _, j in sides do
				local at = o * C(s * 79, 0, j * 27) * A(0, -s * pi / 2, 0)
				prop(m, kit, "Scope", at, 1.13)
			end
		else
			reserve(s * 14, 0, 1.6, 99)
			part(m, "Runner", o * C(s * 14, 0.05, 0), 2.8, 0.1, 198, navy)
			for j = -10, 10 do
				part(m, "Stud", o * C(s * 14, 0.17, 9.5 * j) * A(0, pi / 4, 0), 1.61, 0.14, 1.61, gold)
			end
		end
	end
	if boss then
		part(m, "Tie", o * C(0, 88, 0), 220, 5, 7, navy)
		suspend(m, kit, o * C(0, 45, 0), 43, 1.18)
		for _, s in sides do
			prop(m, kit, "Arcade", o * C(36 * s, 0, 77) * A(0, pi, 0), 0.82)
		end
	else
		for i = 1, 5 do
			station(m, kit, o, slab["Pack" .. i], i, reserve)
		end
		for j = -1, 1 do
			local f = o * C(0, 0, j * 72)
			part(m, "Tie", f * C(0, 77, 0), 310, 5, 7, navy)
			suspend(m, kit, f * C(0, 44, 0), 33, 0.79)
		end
		prop(m, kit, "Arcade", o * C(0, 0, 128) * A(0, pi, 0), 1.17)
	end
	finish()
	m.Parent = parent
end
return Room
