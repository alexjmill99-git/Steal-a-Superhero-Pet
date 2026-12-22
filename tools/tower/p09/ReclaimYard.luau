--!nonstrict
-- P09 · Reclamation Yard. Local +Z follows the route. The gate, pack,
-- encounter and invisible movement limits belong to the shared Yard.
local C, A, V = CFrame.new, CFrame.Angles, Vector3.new
local pi = math.pi
local gold, jade, pine, limestone, teal, bronze = "F2B33D", "38836E", "215956", "C9AD94", "127C86", "BC7736"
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

local function tree(m, f, k)
	part(m, "Trunk", f * C(0, 4 * k, 0) * A(0, 0, 0.22), 2 * k, 9 * k, 2.2 * k, "764333")
	for i = 1, 3 do
		local x = (i - 2) * 5
		local y = if i == 2 then 11 else 8 + 0.42 * i
		part(
			m,
			"Crown",
			f * C(x * k, y * k, 0) * A(0, i * 0.62, 0.06 * i),
			9 * k,
			5 * k,
			7 * k,
			({ "438254", "89C644", "56AE49" })[i]
		)
	end
end

-- Open sky, high islands and clouds are behind the aqueduct, which in
-- turn sits behind the flowering arcade. Only the sky uses a gradient.
local function vista(m, kit, f, r, h, n, front)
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
	gradient.Color = ColorSequence.new(Color3.fromHex("317DE3"), Color3.fromHex("D2FDF8"))
	gradient.Parent = frame
	for j = -n, n do
		local v = (j * 7 + 17) % 11
		local g = f * C(j * span * 0.53, 0, -43 + 2.7 * (j % 2))
		part(m, "Cloud", g * C(0, 5 + v * 0.37, 0), 39, 9, 6, "EFFBFF")
		part(m, "Cloud", g * C(-5, 11 + v * 0.38, 0), 16, 6, 5, "DAF0FF")
		if j % 2 == 0 then
			local at = g * C(0, 31 + v * 2, 0)
			part(m, "Island", at * C(0, -4, 0) * A(0, 0.28, 0.2), 17, 9, 11, "76A8B6")
			part(m, "Meadow", at * C(0, 1, 0), 22, 3, 12, "96CB83")
			part(m, "Crag", at * C(4, -9, 0) * A(0, 0.4, -0.16), 6, 8, 5, "5D829D")
			tree(m, at * C(-4, 2.45, 0), 0.94)
		end
	end
	for j = 1, n do
		local g = f * C((j - (n + 1) / 2) * span, 0, 0)
		local sign = if j % 2 == 0 then -1 else 1
		local k = if front then 0.73 else 0.88
		local island = g * C(6 * sign, 0, -24 + sign)
		part(m, "Shelf", island * C(0, 7, 0), 31, 14, 11, "50837B")
		part(m, "Grass", island * C(0, 15, 0), 34, 2, 13, "72AF54")
		part(m, "Spring", island * C(0, 7, 6.7), 5, 17, 1, "53D4EC")
		part(m, "Foam", island * C(1, 7, 7.33), 0.62, 16, 0.47, "D3FFFF")
		for _, side in sides do
			local cliff = island * C(side * 10, 5, 5.45)
			part(m, "Rock", cliff * A(0, 0, side * 0.15), 7, 12, 4, "41666A")
			part(m, "Fern", cliff * C(0, 8, 1) * A(0, side * 0.25, 0.32), 9, 4, 5, "46873B")
			part(m, "Vine", cliff * C(-2, 5, 3) * A(0, 0, side * 0.2), 1.4, 7, 2, "99CF48")
		end
		if j % 3 == 1 then
			tree(m, island * C(5, 16, 0), 1.38)
			tree(m, island * C(-9, 16, 0), 0.84)
		else
			prop(m, kit, "Arcade", island * C(0, 16, 0), 0.58)
		end
		if not front or (j ~= n / 2 and j ~= n / 2 + 1) then
			prop(m, kit, "Arcade", g * C(0, 3, 0), k * span / 46)
		end
	end
end

local function pennant(m, kit, f, k)
	prop(m, kit, "Lantern", f, k)
	local p = part(m, "Hanger", f * C(0, 26.75 * k, 0), 0.54 * k, 2.1 * k, 0.54 * k, bronze)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromHex("FFBE68")
	light.Range = 36
	light.Brightness = 1.24
	light.Parent = p
end
local function arcade(m, kit, o, s, r, h, n)
	local f = o * A(0, -s * pi / 2, 0) * C(0, 0, -r)
	vista(m, kit, f, r, h, n, false)
	part(m, "Sill", f * C(0, 1.5, 0), 2 * r - 8, 3, 8, limestone)
	part(m, "Wall", f * C(0, (h + 57) * 0.5, 0), 2 * r - 8, h - 57, 5, pine)
	for j = 1, n - 1 do
		local bay = f * C(r * (2 * j / n - 1), 0, 0)
		part(m, "Mullion", bay * C(0, 27.5, 0), 4, 51, 6, jade)
		pennant(m, kit, bay * C(0, 12, 6), 1.07)
		part(m, "Bracket", bay * C(0, 55, 0), 7, 4, 8, limestone)
		part(m, "Hook", bay * C(0, 53, 3), 2, 2, 8, bronze)
	end
end
local function station(m, kit, o, mark, i, reserve)
	local p = o:PointToObjectSpace(mark.WorldPosition)
	local s = math.sign(p.X)
	local bay = Instance.new("Model")
	bay.Name = "FilterBed" .. i
	local f = o * C(s * 109, 0, p.Z) * A(0, -s * pi / 2, 0)
	prop(bay, kit, "Cistern", f, 1.16)
	pennant(bay, kit, f * C(-22, 1, -2), 1)
	part(bay, "Crook", f * C(-22, 39, -4.5), 1.6, 1.4, 6.8, bronze)
	part(bay, "Mast", f * C(-22, 19, -7), 2, 39, 2, pine)
	for j = 1, 3 do
		local at = f * C(15 + 4.75 * j, 0, -1.7 * j)
		local h = 3 + j * 1.82
		part(bay, "Sample", at * C(0, h / 2, 0), 3.8, h, 4, teal)
		part(bay, "Seal", at * C(0, h + 0.36, 0), 4.32, 0.72, 4.33, gold)
	end
	reserve(p.X + s * 3, p.Z, 21, 13)
	local pad = o * C(p.X, 0, p.Z)
	for _, a in sides do
		part(bay, "Bed", pad * C(0, 0.05, a * 12), 33, 0.1, 0.73, teal)
		for _, b in sides do
			part(bay, "Corner", pad * C(16 * b, 0.05, 9 * a), 1, 0.1, 5.27, gold)
		end
	end
	for j = 1, i do
		part(bay, "Leaf", pad * C(s * 20, 0.06, (j - (i + 1) / 2) * 3.3) * A(0, 0.52, 0), 5.8, 0.12, 1.65, jade)
	end
	bay.Parent = m
end

local function vault(m, o, z)
	local f = o * C(0, 0, z)
	part(m, "Ridge", f * C(0, 76, 0), 238, 7, 5, pine)
	for _, s in sides do
		local g = f * C(s * 126, 0, 0)
		part(m, "Buttress", g * C(0, 39, 0), 11, 78, 10, jade)
		part(m, "Cap", g * C(0, 49, 0), 14, 4, 13, limestone)
		part(m, "Trim", g * C(0, 46, 0), 13, 2, 12, gold)
		part(m, "Haunch", g * C(-s * 17, 62, 0) * A(0, 0, -s * 0.66), 44, 9, 8, jade)
		local at = g * C(-s * 74, 0, 0)
		part(m, "Chain", at * C(0, 56, 0), 1, 33, 1, bronze)
		local p = part(m, "Glass", at * C(0, 35, 0), 5, 7, 5, "FFDC92")
		p.Material = Enum.Material.Neon
		local l = Instance.new("PointLight")
		l.Color = Color3.fromHex("FFB963")
		l.Brightness = 1.35
		l.Range = 44
		l.Parent = p
		for _, y in sides do
			part(m, "Cage", at * C(0, 35 + y * 4, 0), 6, 1, 6, gold)
		end
	end
end

function Room.Build(parent, o, boss, kit, slab)
	local m = Instance.new("Model")
	m.Name = if boss then "SplitCourt" else "Reservoir"
	m.WorldPivot = o
	local r, h, n = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local w, d = slab.Size.X, slab.Size.Z
	local reserve, finish = inlay(part, m, o, slab, "Brass", gold, 14, 0.108, "756866")
	for _, s in sides do
		arcade(m, kit, o, s, r, h, n)
		local f = o * C(0, 0, s * r) * A(0, if s == 1 then pi else 0, 0)
		if boss then
			vista(m, kit, f, r, h, n, true)
			prop(m, kit, "Spill", f * C(0, 0, 22), 1.23)
			for _, b in sides do
				prop(m, kit, "Cistern", f * C(55 * b, 0, 27), 1.05)
				prop(m, kit, "Arcade", f * C(56 * b, 0, 13), 0.85)
				pennant(m, kit, f * C(b * 86, 6, 19), 1.14)
				part(m, "Standard", f * C(b * 86, 25, 16), 3, 51, 3, jade)
				part(m, "Crossbar", f * C(b * 86, 50, 19), 4, 1.35, 7, bronze)
			end
		else
			part(m, "Stone", f * C(0, h / 2, 0), 2 * r, h, 6, pine)
			for j = -2, 2 do
				local arch = f * C(55 * j, 0, 8)
				prop(m, kit, "Arcade", arch, 1.1)
				part(m, "Niche", arch * C(0, 20.18, -4.9), 35, 40, 1.8, teal)
				if j ~= 0 then
					prop(m, kit, "Cistern", arch * C(0, 0, 14), 1.12)
				end
			end
			for _, b in sides do
				pennant(m, kit, f * C(b * 29, 3, 15), 1.4)
				part(m, "Hook", f * C(b * 29, 56, 9), 2.2, 2, 13, bronze)
			end
		end
		-- Reservoir water begins beyond the playable slab on every side.
		part(m, "Pool", o * C(s * (r + w / 2) / 2, -0.56, 0), r - w / 2, 0.7, 2 * r, "217486")
		part(m, "Pool", o * C(0, -0.56, s * (r + d / 2) / 2), w, 0.7, r - d / 2, "217486")
		for i = -4, 4 do
			part(m, "Stud", o * C(s * (w / 2 - 1.5), 0.18, d * i / 9), 0.59, 0.12, 0.59, bronze)
		end
	end
	if not boss then
		for i = -2, 2 do
			vault(m, o, i * 56)
		end
		for i = 1, 5 do
			station(m, kit, o, slab["Pack" .. i], i, reserve)
		end
	end
	finish()
	m.Parent = parent
end
return Room
