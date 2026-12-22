--!nonstrict
-- Floor 1 art lives with the local Mob shell. No combat tags, input or touch surfaces.
local C, V, R = CFrame.new, Vector3.new, CFrame.Angles
local pi = math.pi
local navy, blue, brass, ivory, ink, steel = "102751", "2066B0", "E5A337", "FFE6AE", "12203B", "486487"
local function part(parent, name, cf, w, h, d, color)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = V(w, h, d)
	p.CFrame = cf
	p.Color = Color3.fromHex(color)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = h > 0.3
	if color == brass or color == steel then
		p.Material = Enum.Material.Metal
		p.Reflectance = 0.09
	else
		p.Material = Enum.Material.SmoothPlastic
	end
	p.Parent = parent
	return p
end

local function disc(m, n, face, x, y, z, diameter, thickness, color)
	local p = part(m, n, face * C(x, y, z) * R(0, pi / 2, 0), thickness, diameter, diameter, color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Embossed paw on the weighted end of a suspended team pennant.
local function standard(m, face)
	part(m, "Crossbar", face * C(0, 65, 0), 24, 1.8, 2, brass)
	for _, s in { -1, 1 } do
		part(m, "Hanger", face * C(s * 8, 72, 0), 0.7, 14, 0.7, steel)
		part(m, "EdgeBraid", face * C(s * 9.4, 50, 0), 0.85, 29, 1.2, brass)
		part(m, "Tail", face * C(s * 4.6, 33, 0) * R(0, 0, s * 0.48), 10.9, 1.3, 1.5, brass)
	end
	part(m, "Pennant", face * C(0, 50, 0), 18.6, 30, 1, blue)
	part(m, "Point", face * C(0, 40.4, 0) * R(0, 0, pi / 4), 13.1, 13.1, 0.95, blue)
	part(m, "Braid", face * C(0, 61, 0.57), 18, 0.65, 0.32, ivory)
	for _, s in { -1, 1 } do
		part(m, "Chevron", face * C(s * 4.4, 39, 0.6) * R(0, 0, s * 0.48), 10, 1, 0.2, ivory)
	end
	disc(m, "Seal", face, 0, 50, 0.72, 15, 0.6, brass)
	disc(m, "Enamel", face, 0, 50, 1.1, 13.4, 0.5, navy)
	disc(m, "Pad", face, 0, 48.2, 1.6, 5.6, 0.65, ivory)
	for _, s in { -1, 1 } do
		disc(m, "Toe", face, s * 1.66, 53.3, 1.6, 2.65, 0.65, ivory)
		disc(m, "Toe", face, s * 4.55, 50.8, 1.6, 2.25, 0.65, ivory)
	end
end

-- Mechanical strength tester. The backplate carries a graduated force scale.
local function tester(m, face, number)
	local color = if number % 2 == 1 then "1976AE" else "2162BB"
	local function box(name, x, y, z, w, h, d, c)
		return part(m, name, face * C(x, y, z), w, h, d, c)
	end
	box("Plinth", 0, 0.6, 0, 21, 2.2, 15, ink)
	box("Sill", 0, 2, 0, 20, 0.85, 14, brass)
	box("Base", 0, 3.1, 0, 18, 1.6, 12, navy)
	box("Column", 0, 17, -2, 11, 28, 6, navy)
	disc(m, "Head", face, 0, 31, -2, 11, 6, navy)
	disc(m, "Cap", face, 0, 31, 1.1, 8.5, 0.7, brass)
	disc(m, "CapInset", face, 0, 31, 1.55, 6.6, 0.5, ink)
	for _, s in { -1, 1 } do
		box("Bracket", s * 7.25, 8, 0, 2.5, 10, 9, steel)
		box("Collar", s * 7.25, 12.4, 0, 2.9, 1.45, 9.4, brass)
		box("Rail", s * 4.75, 22, 1.15, 0.9, 17, 1.1, brass)
		box("Bolt", s * 7, 6, 4.8, 1.4, 1.4, 0.7, ivory)
	end
	local tilt = (number - 3) * 0.37
	part(m, "GaugeNeedle", face * C(0, 31, 2) * R(0, 0, tilt) * C(0, 1, 0), 0.7, 3, 0.4, ivory)
	disc(m, "Pin", face, 0, 31, 2.25, 1.5, 0.6, brass)
	for i = 1, 5 do
		box("Segment", 0, 16.7 + 1.86 * i, 1.35, 6.3, 1.25, 0.6, if i <= number then "7DE3F9" else steel)
	end
	disc(m, "Ram", face, 0, 10.6, 3.6, 12.5, 6.2, steel)
	disc(m, "Rim", face, 0, 10.6, 7, 14, 2, brass)
	disc(m, "Cushion", face, 0, 10.6, 8.45, 12.6, 1.8, color)
	disc(m, "Target", face, 0, 10.6, 9.5, 8.9, 0.65, ivory)
	disc(m, "Bull", face, 0, 10.6, 10, 5.2, 0.9, "EF8A24")
end

-- Two squat racks behind the finish line, with spare rubber plates.
local function rack(m, base)
	local function box(name, x, y, z, w, h, d, col)
		part(m, name, base * C(x, y, z), w, h, d, col)
	end
	local function round(name, x, y, z, thickness, diameter, col)
		part(m, name, base * C(x, y, z), thickness, diameter, diameter, col).Shape = Enum.PartType.Cylinder
	end
	box("Platform", 0, 0.25, 0, 36, 1.5, 12, navy)
	box("Riser", 0, 1.12, 0, 33, 0.4, 10, steel)
	box("CrossRail", 0, 5, 3, 20, 2, 2, navy)
	for _, s in { -1, 1 } do
		box("Post", s * 8, 8, 3, 2.1, 14, 2.5, navy)
		box("Foot", s * 8, 1.9, 0, 3.8, 1.7, 10, brass)
		box("Cap", s * 8, 15, 3, 2.5, 1.4, 2.9, brass)
		box("Hook", s * 8, 9.65, 0.4, 2.2, 1.55, 4.1, steel)
		for i, col in { "E6852F", "F2B83A", "258BB6" } do
			round("Weight", s * (9 + 1.9 * i), 11, 0, 1.83, 13.3 - 1.52 * i, col)
		end
		round("Clip", s * 15.7, 11, 0, 1.2, 4.25, navy)
		round("Grip", s * 5.25, 11, 0, 3.4, 1.62, ink)
	end
	round("Barbell", 0, 11, 0, 34, 1.27, "B3CAD7")
end

local function track(m, base)
	for _, s in { -1, 1 } do
		for i = -9, 9 do
			local width = if i % 3 == 0 then 3.2 else 1.35
			part(
				m,
				"Ruler",
				base * C(s * (14.5 - width * 0.5), 0.048, i * 10),
				width,
				0.04,
				0.55,
				if i % 3 == 0 then brass else "819DC0"
			)
		end
	end
	for _, z in { -80, 89 } do
		for i = -5, 5 do
			part(m, "Check", base * C(2.25 * i, 0.06, z + (i % 2) * 2.25), 2.24, 0.035, 2.24, "AAC6D1")
		end
	end
	for _, z in { -65, -17, 34, 76 } do
		for j = 0, 1 do
			for _, s in { -1, 1 } do
				part(
					m,
					"Pace",
					base * C(s * 2.8, 0.047, z - 3 * j) * R(0, s * 0.45, 0),
					6.5,
					0.035,
					1.08,
					if j == 0 then "A4C8D9" else "507CA6"
				)
			end
		end
	end
end

-- A stencilled two-digit lane number. The paint stays below combat warnings.
local digits = { "abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd" }
local function numberMark(m, cf, num)
	local segments = {
		a = { 0, 3.2 },
		b = { 1.9, 1.6 },
		c = { 1.9, -1.6 },
		d = { 0, -3.2 },
		e = { -1.9, -1.6 },
		f = {
			-1.9,
			1.6,
		},
		g = {
			0,
			0,
		},
	}
	for i, v in { 0, num } do
		for key in string.gmatch(digits[v + 1], ".") do
			local seg = segments[key]
			local flat = seg[1] == 0
			part(
				m,
				"Stencil",
				cf * C(-seg[1] + (1.5 - i) * 5.85, 0.077, seg[2]),
				if flat then 4.44 else 0.83,
				0.03,
				if flat then 0.83 else 3.2,
				"B1CADA"
			)
		end
	end
end
local function practiceBay(m, cf, index)
	local function paint(name, x, z, width, depth, tint, y, angle)
		return part(m, name, cf * C(x, y, z) * R(0, angle or 0, 0), width, 0.025, depth, tint)
	end
	local enamel = paint("DrillMat", 0, 0, 35, 26, "164675", 0.027)
	enamel.Transparency = 0.17
	enamel.Reflectance = 0.055
	for _, s in { -1, 1 } do
		paint("Sideline", 17.45 * s, 0, 0.58, 26.7, "77B1CA", 0.057)
		paint("Baseline", 0, s * 13, 35, 0.55, "77B1CA", 0.057)
		for _, endSign in { -1, 1 } do
			paint("Corner", s * 15.1, endSign * 13, 5.45, 0.93, brass, 0.077)
			paint("Corner", s * 17.45, endSign * 11, 0.93, 4.8, brass, 0.077)
		end
		for j = 1, 3 do
			paint("Hash", s * (7.4 + j * 2.3), -8.1, 1.05, 3.1, "6292B1", 0.065, -0.4)
		end
	end
	numberMark(m, cf * C(0, 0, -8), index)
end
local function build(m, floor)
	local base = C(floor.Position.X, 0, floor.Position.Z)
	track(m, base)
	for index = 1, 5 do
		local mark = floor:FindFirstChild("Pack" .. index)
		if mark then
			local p = base:PointToObjectSpace(mark.WorldPosition)
			local side = math.sign(p.X)
			practiceBay(m, base * C(p.X + side * 4, 0, p.Z), index)
			local x, z = 112 * side, p.Z
			local pos = V(x, 0, z)
			local cf = CFrame.lookAt(pos, pos + V(side, 0, 0.62))
			tester(m, base * cf, index)
		end
	end
	for _, s in { -1, 1 } do
		rack(m, base * C(51 * s, 0, 121) * R(0, pi + s * 0.22, 0))
		standard(m, base * C(46 * s, 0, 116) * R(0, pi, 0))
		standard(m, base * C(109 * s, 0, 52) * R(0, pi + s * 0.6, 0))
	end
end

local art = workspace:WaitForChild("CalibrationYardArt")
local rooms = script.Parent.Parent.Parent:WaitForChild("Interiors")
local function attach(room)
	if room.Name ~= "Mob" then
		return
	end
	local slab = rooms:WaitForChild("Mob"):WaitForChild("Floor", 10)
	if not slab then
		return
	end
	for i = 1, 5 do
		if not slab:WaitForChild("Pack" .. i, 5) then
			return
		end
	end
	if room.Parent ~= art or room:FindFirstChild("TrainingStations") then
		return
	end
	local m = Instance.new("Folder")
	m.Name = "TrainingStations"
	build(m, slab)
	m.Parent = room
end
art.ChildAdded:Connect(attach)
for _, room in art:GetChildren() do
	attach(room)
end
