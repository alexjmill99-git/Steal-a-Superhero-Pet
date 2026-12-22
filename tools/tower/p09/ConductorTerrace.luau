--!nonstrict
-- P09 · Conductor Terrace. Local +Z follows the route. The gate, pack,
-- encounter and invisible movement limits belong to the shared Yard.
local C, A, V = CFrame.new, CFrame.Angles, Vector3.new
local pi = math.pi
local gold, plum, violet, ivory, bronze = "D79030", "42244C", "663C6E", "D9C4B6", "BA652A"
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

-- Outside the rail, cloud shelves overlap the distant aerial repeaters.
-- The near crown and cable reels are solid models, so the view has parallax.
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
	gradient.Color = ColorSequence.new(Color3.fromHex("3875DF"), Color3.fromHex("FFE6F9"))
	gradient.Parent = frame
	for j = -n, n do
		local a = (j * 13 + 29) % 7
		local g = f * C(j * span * 0.49, 0, -43 + 1.62 * a)
		local y = 6 + 1.27 * a + (if front then 0.57 else 0)
		part(m, "Cloud", g * C(0, y, 0), 33, 8, 7, "D5D0F7")
		part(m, "Cloud", g * C(3, y + 5, 0), 19, 5, 6, "FFF2F8")
		if j % 2 == 0 then
			local t = g * C(0, y + 5, 0)
			part(m, "Needle", t * C(0, 14, 0), 6, 28, 5.35, "A49BD5")
			part(m, "Dais", t * C(0, 26, 0), 14, 3, 10, "BAACDE")
			part(m, "Lantern", t * C(0, 31, 0), 6, 6, 5, "FFE7B3")
			part(m, "Cap", t * C(0, 34, 0), 10, 2, 8, "B698C6")
			part(m, "Finial", t * C(0, 40, 0), 1.5, 10, 1.5, "FFE09B")
		end
	end
	if front then
		prop(m, kit, "Beacon", f * C(0, 8, -21), 1.23)
	end
	for j = 1, n do
		local g = f * C((j - (n + 1) / 2) * span, if front then 0.6 else 0, -18)
		local side = if j % 2 == 0 then 1 else -1
		local k = if side > 0 then 0.65 else 0.83
		prop(m, kit, "Beacon", g * C(side * (if front then 10 else 3), 2 + (j * 7 % 13), 0), k)
		part(m, "Vapor", g * C(-side * 5, 2, 7), 42, 10, 9, "F0DFFA")
		part(m, "Vapor", g * C(-side * 11, 8, 8), 19, 6, 8, "FBEFFA")
	end
end

local function gallery(m, kit, f, r, h, n, front)
	horizon(m, kit, f, r, h, n, front)
	local span = 2 * r / n
	local width = if front then 2 * r + 7 else 2 * r - 7
	part(m, "Parapet", f * C(0, 4, 0), width, 8, 7, plum)
	part(m, "Coping", f * C(0, 8.6, 0), width, 1.2, 7, gold)
	part(m, "Frieze", f * C(0, (h + 61) / 2, 0), width, h - 61, 7, violet)
	part(m, "Fascia", f * C(0, 60, 0), width, 2, 7, gold)
	for i = 1, n - 1 do
		if front and i == n / 2 then
			continue
		end
		local t = f * C(span * i - r, 0, 0)
		part(m, "Pier", t * C(0, 34, 0), 10, 50, 8, ivory)
		prop(m, kit, "Dynamo", t * C(0, 0, 14), 1.06)
		part(m, "Cornice", t * C(0, 60.6, 14.7), 21, 2.6, 18, plum)
	end
	for j = 1, n do
		if front and math.abs(j - (n + 1) / 2) < 1 then
			continue
		end
		local g = f * C((j - (n + 1) / 2) * span, 9.2, 1.5)
		prop(m, kit, "Diadem", g, 0.82)
	end
end

local function station(m, kit, o, mark, i, reserve)
	local p = o:PointToObjectSpace(mark.WorldPosition)
	local s = math.sign(p.X)
	local bay = Instance.new("Model")
	bay.Name = "Switchboard" .. i
	local f = o * C(s * 107, 0, p.Z) * A(0, -s * pi / 2, 0)
	prop(bay, kit, "Switch", f, 1.23)
	for t = 1, i do
		local x = (t - (i + 1) / 2) * 5.7
		local at = f * C(x, 0, -16)
		local h = 15 + t * 2.9
		part(bay, "Fuse", at * C(0, h / 2, 0), 4, h, 5, plum)
		part(bay, "Cap", at * C(0, h + 0.75, 0), 5, 1.5, 6, gold)
		local lamp = part(bay, "Bulb", at * C(0, h + 3.5, 0), 3.5, 4, 4, "FFCC70")
		lamp.Material = Enum.Material.Neon
		if t == 1 then
			local light = Instance.new("PointLight")
			light.Range = 46
			light.Brightness = 0.86
			light.Color = Color3.fromHex("FFD980")
			light.Parent = lamp
		end
	end
	reserve(p.X + s * 2, p.Z, 19, 13)
	local pad = o * C(p.X, 0, p.Z)
	for _, a in sides do
		part(bay, "Trace", pad * C(0, 0.05, a * 12), 32, 0.1, 0.8, violet)
		for _, b in sides do
			part(bay, "Contact", pad * C(15 * b, 0.05, 9 * a), 2, 0.1, 5.2, gold)
		end
	end
	for j = 1, i do
		part(bay, "Pin", pad * C(s * 19, 0.07, (j - (i + 1) / 2) * 3.8), 2, 0.14, 2, gold)
	end
	bay.Parent = m
end

local function lines(m, kit, o, s, boss)
	local span = if boss then 80 else 84
	local count = if boss then 2 else 3
	local x = s * (if boss then 33 else 40)
	for i = 1, count do
		local z = (i - (count + 1) / 2) * span
		prop(m, kit, "Festoon", o * C(x, 54, z) * A(0, s * pi / 2, 0), span / 100)
	end
	for i = 0, count do
		local z = (i - count / 2) * span
		local f = o * C(x - s * 2.9, 0, z)
		part(m, "Socket", f * C(0, 54, 0), 11, 7, 6, gold)
		if i == 0 or i == count then
			part(m, "Support", f * C(0, 26, 0), 10, 52, 9, plum)
			part(m, "Trim", f * C(0, 47, 0), 12, 3, 12, ivory)
			part(m, "Strip", f * C(0, 24, -math.sign(z) * 4.55), 2, 36, 1, gold)
		else
			local h = if boss then 94 else 80
			part(m, "CeilingRose", f * C(0, h - 1.8, 0), 9, 3, 8, gold)
			part(m, "Hanger", f * C(0, (h + 56) / 2, 0), 2, h - 56, 2, bronze)
			local lamp = part(m, "Porcelain", f * C(0, 49, 0), 5, 4, 4, "FFE39C")
			lamp.Material = Enum.Material.Neon
			local light = Instance.new("PointLight")
			light.Brightness = 0.95
			light.Color = Color3.fromHex("FFD586")
			light.Range = 52
			light.Parent = lamp
		end
	end
end

function Room.Build(parent, o, boss, kit, slab)
	local m = Instance.new("Model")
	m.Name = if boss then "CrownCourt" else "SwitchHall"
	m.WorldPivot = o
	local r, h, n = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local w, d = slab.Size.X, slab.Size.Z
	local reserve, finish = inlay(part, m, o, slab, "Brass", gold, 12, 0.1, "87718C")
	for _, s in sides do
		gallery(m, kit, o * A(0, -s * pi / 2, 0) * C(0, 0, -r), r, h, n, false)
		local f = o * C(0, 0, s * r) * A(0, if s == 1 then pi else 0, 0)
		gallery(m, kit, f, r, h, n, true)
		local at = o * C(0, 0, s * (if boss then 78 else 125)) * A(0, if s == 1 then pi else 0, 0)
		prop(m, kit, "Diadem", at, if boss then 1 else 1.32)
		for _, b in sides do
			local x = b * (if boss then 75 else 98)
			prop(m, kit, "Dynamo", at * C(x, 0, 4), 1.19)
			if boss then
				prop(m, kit, "Switch", o * C(s * 80, 0, b * 26) * A(0, -s * pi / 2, 0), 1.1)
			end
		end
		lines(m, kit, o, s, boss)
		part(m, "Skirt", o * C(s * (r + w / 2) / 2, -0.56, 0), r - w / 2, 0.7, 2 * r, "48204F")
		part(m, "Skirt", o * C(0, -0.56, s * (r + d / 2) / 2), w, 0.7, r - d / 2, "48204F")
		if not boss then
			reserve(s * 14, 0, 1.6, 99)
			part(m, "Guide", o * C(s * 14, 0.05, 0), 2.8, 0.1, 198, violet)
			for j = -10, 10 do
				part(m, "Stud", o * C(s * 14, 0.17, 9.5 * j), 1.72, 0.14, 2.1, gold)
			end
		end
	end
	if not boss then
		for i = 1, 5 do
			station(m, kit, o, slab["Pack" .. i], i, reserve)
		end
	end
	finish()
	m.Parent = parent
end
return Room
