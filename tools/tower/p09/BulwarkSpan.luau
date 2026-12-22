--!nonstrict
-- P09 · Bulwark Span. Local +Z follows the route. The gate, pack,
-- encounter and invisible movement limits belong to the shared Yard.
local C, A, V = CFrame.new, CFrame.Angles, Vector3.new
local pi = math.pi
local gold, navy, slate, ashlar, bronze = "DA9533", "293656", "495C80", "7786A4", "AD671C"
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
end

-- Only the sky gradient is flat. The far ridge, towers, elevated road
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
	gradient.Color = ColorSequence.new(Color3.fromHex("3E94E0"), Color3.fromHex("EDF6FF"))
	gradient.Parent = frame
	for j = -n, n do
		local a = (j * 13 + 29) % 7
		local g = f * C(j * span * 0.49, 0, -43 + 1.62 * a)
		local y = 6 + 1.27 * a + (if front then 0.57 else 0)
		part(m, "Cloud", g * C(0, y, 0), 33, 8, 7, "CFDFF8")
		part(m, "Cloud", g * C(3, y + 5, 0), 19, 5, 6, "F4FAFF")
		if j % 2 == 0 then
			local t = g * C(0, y + 6, 0)
			part(m, "Bluff", t * C(0, 11, 0), 12, 27, 6.7, "98B1D6")
			part(m, "Ledge", t * C(0, 24, 0), 17, 4, 11, "B5D2E7")
			part(m, "Watch", t * C(0, 30, 0), 8, 8, 7, "8EA7D4")
			part(m, "Roof", t * C(0, 35, 0), 11, 2, 10, "6493B3")
			part(m, "Spear", t * C(0, 40, 0), 1.3, 9, 1.3, "F6D175")
		end
	end
	for j = 1, n do
		local g = f * C((j - (n + 1) / 2) * span, if front then 0.62 else 0, -19)
		local x = if j % 2 == 1 then -1 else 1
		local level = 0.7 + j * 0.018
		prop(m, kit, "Viaduct", g * C(0, -4 + 2 * x, 0), level)
		part(m, "Cloudbank", g * C(x * 7, 3, 6), 36, 9, 7, "DEEEFF")
		part(m, "Cloudbank", g * C(x * 14, 9, 7), 18, 6, 8, "F3F9FF")
	end
end

local function gallery(m, kit, f, r, h, n, front)
	horizon(m, kit, f, r, h, n, front)
	local span = 2 * r / n
	local width = 2 * r + (if front then 7 else -7)
	part(m, "Rampart", f * C(0, 4, 0), width, 8, 7, navy)
	part(m, "Coping", f * C(0, 8.6, 0), width, 1.2, 7, gold)
	part(m, "Wall", f * C(0, (h + 63) / 2, 0), width, h - 63, 7, slate)
	part(m, "StringCourse", f * C(0, 62, 0), width, 2, 7, gold)
	for i = 1, n do
		prop(m, kit, "Arcade", f * C((i - (n + 1) / 2) * span, 9.2, 0), if i == 1 or i == n then 0.83 else 0.91)
		if i < n then
			local x = span * i - r
			local at = f * C(x, 0, 0)
			part(m, "Pier", at * C(0, 35, 0), 9, 52, 8, slate)
			prop(m, kit, "Standard", at * C(0, 0, 10), 1.03)
		end
	end
end

local function garrison(m, kit, o, mark, i, reserve)
	local p = o:PointToObjectSpace(mark.WorldPosition)
	local s = math.sign(p.X)
	local bay = Instance.new("Model")
	bay.Name = "Armoury" .. i
	local f = o * C(s * 103, 0, p.Z) * A(0, -s * pi / 2, 0)
	prop(bay, kit, "Rack", f, 1.28)
	for t = 1, i do
		local at = f * C((t - (i + 1) / 2) * 6.5, 0, -13)
		local h = 14 + 3.3 * t
		part(bay, "Pike", at * C(0, h / 2, 0), 2, h, 2, bronze)
		part(bay, "Point", at * C(0, h + 1.5, 0) * A(0, 0, pi / 4), 3, 3, 1.6, gold)
		part(bay, "Pennant", at * C(2.25, h - 2.8, 0), 3.2, 4, 1, "097E80")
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

-- Keep the whole gatehouse beyond the court and clear of both return lines.
local function gatehouse(m, kit, f)
	part(m, "Gate", f * C(0, 26.5, -8), 74, 55, 9, navy)
	prop(m, kit, "Vault", f * C(0, 0, 2), 1.38)
	for _, s in sides do
		local at = f * C(47 * s, 0, 2)
		part(m, "Bastion", at * C(0, 32.5, 0), 29, 59, 24, slate)
		part(m, "Plinth", at * C(0, 5.7, 0), 31, 12.6, 26, navy)
		for _, y in { 13, 52.6, 63 } do
			part(m, "Belt", at * C(0, y, 0), 32, 2, 27, gold)
		end
		for j = -1, 1 do
			local p = at * C(j * 9, 0, 12)
			local window = part(m, "Loophole", p * C(0, 58, 0), 3, 6, 1.2, "FFCD73")
			window.Material = Enum.Material.Neon
			part(m, "Merlon", p * C(0, 67, -2), 6, 6, 6, ashlar)
		end
		prop(m, kit, "Escutcheon", at * C(0, 37, 13.2), 0.94)
		prop(m, kit, "Standard", f * C(28.1 * s, 0, 15), 0.93)
	end
	for i = -4, 4 do
		part(m, "Battlement", f * C(i * 7, 57.5, -8), 5, 7, 7, ashlar)
	end
end

function Room.Build(parent, o, boss, kit, slab)
	local m = Instance.new("Model")
	m.Name = if boss then "HighKeep" else "Garrison"
	m.WorldPivot = o
	local r, h, n = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local w, d = slab.Size.X, slab.Size.Z
	local reserve, finish = inlay(part, m, o, slab, "Brass", gold, 12, 0.1, "687896")
	for _, s in sides do
		gallery(m, kit, o * A(0, -s * pi / 2, 0) * C(0, 0, -r), r, h, n, false)
		gallery(m, kit, o * C(0, 0, s * r) * A(0, if s == 1 then pi else 0, 0), r, h, n, true)
		part(m, "Skirt", o * C(s * (r + w / 2) / 2, -0.56, 0), r - w / 2, 0.7, 2 * r, navy)
		part(m, "Skirt", o * C(0, -0.56, s * (r + d / 2) / 2), w, 0.7, r - d / 2, navy)
		if boss then
			for _, j in sides do
				local at = o * C(s * 79, 0, j * 27) * A(0, -s * pi / 2, 0)
				prop(m, kit, "Rack", at, 1.08)
				prop(m, kit, "Standard", at * C(0, 0, -13), 1.11)
			end
		else
			reserve(s * 14, 0, 1.6, 99)
			part(m, "Runner", o * C(s * 14, 0.05, 0), 2.8, 0.1, 198, navy)
			for j = -10, 10 do
				part(m, "Stud", o * C(s * 14, 0.17, 9.5 * j), 1.72, 0.14, 2.1, gold)
			end
		end
	end
	if boss then
		gatehouse(m, kit, o * C(0, 0, 82) * A(0, pi, 0))
	else
		for i = 1, 5 do
			garrison(m, kit, o, slab["Pack" .. i], i, reserve)
			local f = o * C(0, 0, (i - 3) * 52)
			part(m, "Tie", f * C(0, 77, 0), 310, 5, 7, navy)
			prop(m, kit, "Cresset", f * C(0, 54, 0), 1.01)
			local p = part(m, "Wick", f * C(0, 56, 0), 1, 1, 1, gold)
			local light = Instance.new("PointLight")
			light.Range = 60
			light.Brightness = 1.6
			light.Color = Color3.fromHex("FFCD78")
			light.Parent = p
		end
		local endWall = o * C(0, 0, 129) * A(0, pi, 0)
		prop(m, kit, "Arcade", endWall, 1.17)
		for _, s in sides do
			prop(m, kit, "Standard", endWall * C(s * 36, 0, 3), 1.18)
		end
	end
	finish()
	m.Parent = parent
end
return Room
