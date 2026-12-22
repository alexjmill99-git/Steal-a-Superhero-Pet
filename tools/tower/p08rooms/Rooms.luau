--!nonstrict
-- Client-side architecture only. The replicated Yard hulls, attachments and
-- encounters remain authoritative. The caller owns lighting and portal state.
local Rooms = {}
local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local pi = math.pi
local metal, glow = Enum.Material.Metal, Enum.Material.Neon
local gold, ivory, amber = "EBA83E", "FFE3A1", "FFCF62"
local signs = { -1, 1 }
local grove = {
	timber = "5C3627",
	edge = "92532C",
	masonry = "E4CA96",
	wall = "B38153",
	tile = "295B59",
	print = "AADAC1",
	lines = "89ABA4",
	dark = "143930",
	color = "067147",
	highlight = "ACED48",
}
local basin = {
	timber = "115469",
	edge = "177E96",
	masonry = "FFDEA0",
	wall = "DFA663",
	tile = "166581",
	print = "FFE1A2",
	lines = "AD875B",
	dark = "173A60",
	color = "026E9A",
	highlight = "FFE17A",
}

local function piece(m, name, cf, w, h, d, color, finish)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = V(w, h, d)
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = h > 0.4 and finish ~= glow
	p.Material = finish or (if color == gold then metal else Enum.Material.SmoothPlastic)
	p.Color = Color3.fromHex(color)
	if p.Material == metal then
		p.Reflectance = 0.09
	end
	p.Parent = m
	return p
end

local function dial(m, n, cf, diameter, depth, color, finish)
	local p = piece(m, n, cf * A(0, pi / 2, 0), depth, diameter, diameter, color, finish)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function beam(m, n, cf, a, b, width, height, color)
	local mid = (a + b) / 2
	return piece(m, n, cf * CFrame.lookAt(mid, b), width, height, (b - a).Magnitude, color)
end

local function place(m, template, cf, scale)
	local copy = template:Clone()
	copy:ScaleTo(scale)
	copy:PivotTo(cf)
	copy.Parent = m
	return copy
end

local function cloud(m, f, w, h, d, color)
	local carrier = piece(m, "Cloud", f, 1, 1, 1, color)
	carrier.CastShadow = false
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = V(w, h, d)
	mesh.Parent = carrier
end

local function seal(m, f, p, scale)
	-- A sprouting relay baton or the eight points of the Regent's sun.
	if p == grove then
		piece(m, "Shoot", f * A(0, 0, -0.59), 1.25 * scale, 11 * scale, 0.6, gold)
		for i, s in signs do
			local a = f * C(3 * s * scale, (i * 2.9 - 2) * scale, 0.15) * A(0, 0, -0.8 * s)
			dial(m, "Leaf", a, 4 * scale, 0.7, ivory).Size = V(0.7, 7.5 * scale, 3.6 * scale)
			dial(m, "Vein", a * C(0, -0.8 * scale, 0.39), 2 * scale, 0.14, p.color).Size =
				V(0.14, 4.2 * scale, 1.25 * scale)
		end
	else
		for i = 0, 3 do
			piece(m, "Ray", f * A(0, 0, pi * i / 4), 1.7 * scale, 13 * scale, 0.48, gold)
		end
		dial(m, "Halo", f * C(0, 0, 0.12), 9 * scale, 0.5, p.dark)
		dial(m, "Sun", f * C(0, 0, 0.6), 7.5 * scale, 0.8, "FFCF43", metal)
	end
end

local function banner(m, f, p)
	piece(m, "Crossbar", f * C(0, 14, 0), 23, 1.25, 1.6, gold)
	piece(m, "Pennant", f, 18, 27, 0.68, p.color)
	piece(m, "Point", f * C(0, -9, 0) * A(0, 0, pi / 4), 12.7, 12.7, 0.64, p.color)
	for _, s in signs do
		piece(m, "Braid", f * C(s * 8.8, 2.1, 0.43), 0.65, 23, 0.3, gold)
		piece(m, "Tip", f * C(s * 4.4, -13.5, 0.4) * A(0, 0, s * pi / 4), 13, 0.7, 0.33, gold)
		piece(m, "Loop", f * C(s * 6, 14, 0.2), 1, 3, 1.9, p.dark)
	end
	seal(m, f * C(0, -1, 0.6), p, 1.08)
end

local function clock(m, f, p)
	dial(m, "ClockCase", f, 32, 4.3, p.timber)
	dial(m, "ClockRim", f * C(0, 0, 2), 30.8, 2, gold)
	dial(m, "Porcelain", f * C(0, 0, 3.1), 27.5, 0.7, "FFDE9A")
	for i = 1, 12 do
		piece(
			m,
			"Hour",
			f * A(0, 0, pi * i / 6) * C(0, 11.9, 3.55),
			0.87,
			if i % 3 == 0 then 2.5 else 1.45,
			0.35,
			p.timber
		)
	end
	for i, a in { 0.85, -1.08 } do
		piece(m, "Hand", f * A(0, 0, a) * C(0, 1.6 + i * 1.5, 3.9), 1.16, 6 + i * 2.1, 0.56, p.timber)
	end
	dial(m, "Spindle", f * C(0, 0, 4.4), 3.2, 0.9, gold)
end

local function lantern(m, f, p, green)
	piece(m, "LanternCase", f, 5.2, 14, 2.8, p.dark)
	piece(m, "LampGlass", f * C(0, 0, 1.65), 3.85, 11, 2, if green then p.highlight else amber, glow)
	for _, s in signs do
		piece(m, "LampCap", f * C(0, s * 6, 0.4), 5.5, 1.35, 5.5, gold)
		piece(m, "LampCage", f * C(s * 1.95, 0, 2.5), 0.38, 11, 0.58, p.edge)
	end
end

local function pillar(m, f, p, height, lightY)
	piece(m, "Pier", f * C(0, height / 2, 0), 8, height, 8, p.timber)
	piece(m, "Flute", f * C(0, height / 2, 4.08), 5.1, height - 19, 0.42, p.edge)
	for _, y in { 4.2, height - 3.2 } do
		piece(m, "Plinth", f * C(0, y, 0), 10.5, 8.6, 10.5, p.wall)
		piece(m, "Collar", f * C(0, if y < 10 then y + 4 else y - 4, 0), 11, 2.5, 11, gold)
	end
	lantern(m, f * C(0, lightY, 5.7), p)
end

-- One solid sky per open wall. All mountains, settlements, and cloud banks
-- are native geometry, shared with the tower kit wherever possible.
local garden = require(script.Parent:WaitForChild("WindowGarden"))
local canopy = require(script.Parent:WaitForChild("CanopyVista"))
local sunwell = require(script.Parent:WaitForChild("SunwellVista"))

local function sky(m, face, r, depth)
	local width = 2 * (r + depth) + 8
	local wall = piece(m, "Horizon", face * C(0, 88, -depth), width, 300, 1, "8DD9FA")
	wall.CastShadow = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Vista"
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(16, 384)
	gui.LightInfluence = 0.02
	gui.ZOffset = -2000 -- backdrop: sort behind the portals, signs and packs in front of it
	gui.Brightness = 1.08
	gui.MaxDistance = 1000000
	gui.Active = false
	local air = Instance.new("Frame")
	air.Name = "Sky"
	air.BackgroundColor3 = Color3.new(1, 1, 1)
	air.Size = UDim2.fromScale(1, 1)
	air.BorderSizePixel = 0
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex("3279D9")),
		ColorSequenceKeypoint.new(0.47, Color3.fromHex("39B5F7")),
		ColorSequenceKeypoint.new(0.72, Color3.fromHex("B5EFFF")),
		ColorSequenceKeypoint.new(1, Color3.fromHex("E5FFF6")),
	})
	shade.Parent = air
	air.Parent = gui
	gui.Parent = wall
end

-- The upper skyline uses pairs of asymmetric cuts, with an offset shoulder
-- picking up a second face color. No editable texture or mesh budget needed.
local function skyline(m, f, r, depth, seed, green)
	local rng = Random.new(seed * 217 + r)
	local u = depth / 87
	local function slope(x, y, z, w, h, d, high, color)
		local part = Instance.new("WedgePart")
		part.Name = "Ridge"
		part.Size = V(d * u, h, w)
		part.CFrame = f * C(x, y, z * u) * A(0, high * pi / 2, 0)
		part.Color = Color3.fromHex(color)
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = m
	end
	local function panel(name, x, y, z, w, h, d, hex)
		local part = piece(m, name, f * C(x, y, z * u), w, h, d * u, hex)
		part.CastShadow = false
	end
	for j = -3, 3 do
		local x = j * 74 + rng:NextNumber(-18, 18)
		local y = rng:NextNumber(65, 94)
		local w = rng:NextNumber(35, 68)
		panel("CloudBank", x, y, -84, w, 5, 3, "D2F4FF")
		panel("CloudBank", x + 4, y + 4, -84, w * 0.64, 6, 4, "F2FAFF")
		panel("CloudBank", x - 4, y + 8, -84, w * 0.31, 6, 3, "FFFEFA")
		panel("CloudBank", x - 15, y - 5, -84, w * 0.52, 1.5, 2, "B7EDFA")
		for _, sign in { -1, 1 } do
			slope(x + 4 + sign * (w * 0.32 + 2.96), y + 4, -84, 6, 6, 3.98, -sign, "F2FAFF")
		end
	end
	for layer = 1, 2 do
		local z = if layer == 1 then -79 else -72
		local spacing = if layer == 1 then 59 else 48
		local light = if layer == 1 then "9BD7FF" elseif green then "60C5C8" else "73C6F8"
		local shade = if layer == 1 then "6EB7EB" elseif green then "378EA8" else "668DCA"
		local base = if layer == 1 then 26 else 12
		local n = math.ceil((r + depth) / spacing)
		panel("Foothills", 0, base - 24, z, 2 * (r + depth), 48, 3, shade)
		for j = -n, n do
			local x = (j + 0.31 * layer - 0.6) * spacing + rng:NextNumber(-9, 9)
			local h = rng:NextNumber(29, 50) + (if layer == 2 then -4 elseif j % 3 == 0 then 8 else 0)
			local left = rng:NextNumber(32, 51)
			local right = rng:NextNumber(29, 56)
			local d = if j % 2 == 0 then 3 else 4
			local shoulder = if j % 2 == 0 then z + 1.6 else z + 1.95
			slope(x - left / 2, base + h / 2, z, left, h, d, 1, light)
			slope(x + right / 2, base + h / 2, z, right, h, d, -1, shade)
			-- Tilt the shoulders independently and split the long faces with foothills.
			local t = if j % 2 == 0 then 1 else -1
			local a = x + t * right * 0.44
			local b = h * (if j % 3 == 0 then 0.65 else 0.78)
			slope(a - 14, base + b / 2, shoulder, 28, b, 2.5, 1, light)
			slope(a + 12, base + b / 2, shoulder, 24, b, 2.5, -1, shade)

			if layer == 1 then
				local cap = if j % 2 == 0 then 0.17 else 0.24
				slope(x - left * cap / 2, base + h * (1 - cap / 2), z + d / 2, left * cap, h * cap, 0.46, 1, "EBFFFF")
				slope(
					x + right * cap / 2,
					base + h * (1 - cap / 2),
					z + d / 2,
					right * cap,
					h * cap,
					0.46,
					-1,
					"B8E4FC"
				)
				if j % 2 == 0 then
					panel("HighMist", a + 1, base + b - 5, -75.3, 26, 2, 0.7, "BCE9FE")
					panel("HighMist", a + 4, base + b - 3, -75.3, 14, 2.2, 0.8, "E9F8FF")
				end
			end
		end
	end
end

local function panorama(m, face, p, kit, r, seed, plants)
	-- A 32 stud inter-room gap bounds the north end of the field.
	local narrow = seed == 2 and r == 156
	local depth = if narrow then 28 else 87
	local scene = Instance.new("Model")
	scene.Name = if p == grove then "CanopyValley" else "SolarValley"
	scene.WorldPivot = face
	local setup = if p == grove then canopy else sunwell
	sky(scene, face, r, depth)
	skyline(scene, face, r, depth, seed, p == grove)
	setup(scene, face, kit, r, seed, depth, piece, place)
	scene.Parent = m
	local count = if r == 156 then 6 else 4
	local span = 2 * r / count
	local rng = Random.new(seed * 6547 + r)
	for j = 1, count - 1 do
		if seed == 2 and j == count / 2 then
			continue
		end
		local x = (j - count / 2) * span
		local scale = rng:NextNumber(0.79, 1.19)
		local offset = rng:NextNumber(-10, 10)
		local yaw = rng:NextNumber(-pi, pi)
		local d = if narrow then 13 else rng:NextNumber(23, 46)
		local anchor = face * C(x + offset, if p == grove then -11 else -6, -d) * A(0, yaw, 0)
		if narrow then
			scale *= 0.55
		end
		if p == grove then
			place(m, plants.Bower or kit.Broadleaf, anchor, scale * (if plants.Bower then 1.21 else 1.72))
		else
			place(m, plants.Palm or kit.Palm, anchor, scale * 1.17)
		end
	end
end

local function flowers(m, bay, p, plants, j, span)
	local offset = (if j % 2 == 0 then -1 else 1) * span * 0.26
	local bed = bay * C(offset, 8.4, 3.65)
	piece(m, "WindowBox", bed * C(0, 1.6, 0), 15, 3.3, 6.1, p.dark)
	piece(m, "Lip", bed * C(0, 3.3, 0), 15.8, 0.72, 6.55, if p == grove then p.edge else p.masonry)
	piece(m, "BrassLine", bed * C(0, 0.7, 0), 15.35, 0.4, 6.35, gold)
	if plants.Fronds then
		place(m, plants.Fronds, bed * C(0, 3.7, 0), if j % 3 == 0 then 1.17 else 1)
	else
		for i = -2, 2 do
			cloud(m, bed * C(i * 3, 4.75, 0), 4.3, 3 + i % 2, 4, if i % 2 == 0 then "569F43" else "398255")
		end
	end
end

local function casement(m, bay, p, j, span, height, plants)
	-- Leave the center of the lower panes clear at character height.
	if p == grove then
		local head = height - 28
		piece(m, "Transom", bay * C(0, head, 1), span, 1.4, 2.6, p.timber)
		piece(m, "BrassLine", bay * C(0, head - 0.47, 2.32), span, 0.31, 0.17, gold)
		for _, s in signs do
			local post = bay * C(s * span * 0.193, 0, 1.1)
			piece(m, "Mullion", post * C(0, height * 0.5, 0), 0.84, height - 14, 2.2, p.timber)
			piece(m, "Bead", post * C(0, height * 0.5, 1.13), 0.31, height - 14, 0.16, p.edge)
			piece(m, "Foot", post * C(0, 9.25, 0), 1.7, 2, 2.8, gold)
			beam(m, "Fanlight", bay, V(0, head, 1), V(s * span * 0.19, head + 11, 1), 1.1, 1.25, p.edge)
		end
		dial(m, "Rose", bay * C(0, head, 2.55), 3.2, 1.2, gold)
		if plants.Fronds then
			place(m, plants.Fronds, bay * C(span * 0.28, height - 13, 4.5), 1.6)
		end
	else
		for _, s in signs do
			local jamb = bay * C((span / 2 - 5.2) * s, 0, 4.2)
			piece(m, "Jamb", jamb * C(0, 19, 0), 2.6, 22, 4.2, "F2BC73")
			piece(m, "Reed", jamb * C(0, 19, 2.25), 1.12, 22, 0.85, "FFECC2")
			piece(m, "Capital", jamb * C(0, 29.4, 0), 4.9, 2.15, 6.8, gold)
			piece(m, "Keel", jamb * C(0, 28.12, 0), 4.25, 0.68, 6.25, p.dark)
			local block = jamb * C(0, 11.1, 0.8)
			piece(m, "Enamel", block, 5.2, 5.2, 5.6, p.tile)
			piece(m, "Lozenge", block * C(0, 0, 2.98) * A(0, 0, pi / 4), 2.35, 2.35, 0.51, gold)
		end
	end
	flowers(m, bay, p, plants, j, span)
end

-- Pillars are aligned with YardAtmosphere's light sockets. Its reflection
-- pass still sees six bays in a mob room and four bays in a court.
local function facade(m, f, p, kit, side, boss, radius, height, count, plants)
	local span = 2 * radius / count
	local lightY = 33 * span / 52
	local front = side == 2
	local open = side ~= 0 and not (front and boss and p == basin)
	if open then
		panorama(m, f, p, kit, radius, side, plants)
	end
	piece(m, "Dado", f * C(0, 3, 1), 2 * radius, 7, 5, p.masonry)
	piece(m, "Sill", f * C(0, 7, 1.5), 2 * radius, 1.7, 7, p.timber)
	piece(m, "Cap", f * C(0, 8, 1.7), 2 * radius, 0.55, 7.1, gold)
	piece(m, "Frieze", f * C(0, height - 6, 0), 2 * radius, 12, 5, p.masonry)
	piece(m, "Crown", f * C(0, height - 11, 3), 2 * radius, 1.9, 2.5, p.timber)
	for j = 0, count do
		local x = (j - count * 0.5) * span
		local post = f * C(x, 0, 2.5)
		-- One corner post, and an uninterrupted view between the boughs.
		if (side % 2 == 0 or (j > 0 and j < count)) and not (front and x == 0) then
			pillar(m, post, p, height, lightY)
		end
		if j == count then
			break
		end
		local bay = f * C(x + span / 2, 0, 0)
		local outer = j == 0 or j == count - 1
		local center = math.abs(x + span / 2) < span
		local sealed = not open or (front and (if p == grove then outer else center))
		if sealed then
			piece(m, "Masonry", bay * C(0, height / 2, 0), span, height, 3, p.masonry)
			for i = 1, 3 do
				piece(m, "Ashlar", bay * C(0, 17 * i, 1.56), span, 0.27, 0.2, p.wall)
			end
			if p == grove and outer then
				clock(m, bay * C(0, 38, 2.6), p)
			end
		else
			casement(m, bay, p, j, span, height, plants)
			if p == basin then
				-- The arch ends butt into the shared piers, with the water beyond.
				place(m, kit.Arch, bay * C(0, 5, 1), span / 32)
				piece(m, "Lintel", bay * C(0, height - 14, 0), span, 11, 5, p.masonry)
			end
		end
		if p == grove then
			for _, s in signs do
				piece(
					m,
					"Knee",
					bay * C(s * (span / 2 - 9), height - 17, 5.6) * A(0, 0, -s * pi / 4),
					5,
					25,
					5.5,
					p.timber
				)
				dial(m, "Pin", bay * C(s * (span / 2 - 9), height - 17, 8.5), 2, 1, gold)
			end
		end
	end
end

local function overhead(m, o, p, boss, r, height, count)
	local span = 2 * r / count
	local y = height - 3
	for i = 1, count - 1 do
		local z = span * (i - count / 2)
		local b = o * C(0, y, z)
		piece(m, "Tie", b, r * 2, 5, 6, p.timber)
		for _, s in signs do
			local off = r * 0.56 * s
			piece(m, "Tray", b * C(off, -2.8, 0), 10, 1, 6.6, gold)
			piece(m, "Panel", b * C(off, -3.5, 0), 8.5, 0.5, 5, "FFEAC4", glow)
			if p == grove then
				piece(m, "WallBrace", b * C((r - 17) * s, -12, 0) * A(0, 0, -s * pi / 4), 5, 42, 5, p.timber)
			end
		end
	end
	for _, s in signs do
		piece(m, "Rafter", o * C(0.55 * r * s, y, 0), 4.4, 4, 2 * r, p.timber)
		piece(m, "LightRail", o * C(s * 8.5, y - 2, 0), 2.2, 6, 2 * r, gold)
	end
	piece(m, "Daylight", o * C(0, y - 3, 0), 15, 2, r * 2, if p == grove then "BAFFE3" else "FFF2DE", glow)
	for i = 0, count - 1 do
		local z = (i + 0.5) * span - r
		piece(m, "Brace", o * C(0, y - 4, z), 19, 1.7, 2, p.timber)
	end
	if boss then
		for _, s in signs do
			local flag = o * C(s * 79, height - 27, 24) * A(0, pi - s * 0.28, 0)
			banner(m, flag, p)
			piece(m, "Hanger", flag * C(0, 21, 0), 1, 14, 1, p.timber)
		end
	end
end

-- The hanging road is intentionally above the flight line of the largest
-- followers. Its ends pass into the balconies, never across the accent lights.
local function village(m, o, kit, boss)
	if boss then
		place(m, kit.SplitTrunk, o * C(0, -0.2, 83) * A(0, pi, 0), 1.72)
		for _, s in signs do
			place(m, kit.Broadleaf, o * C(s * 55, 47, 95) * A(0, pi, 0), 1.75)
			beam(m, "Branch", o, V(36 * s, 52, 83), V(55 * s, 54, 95), 7, 7, grove.timber)
		end
	else
		for _, z in { 5, 112 } do
			local scale = if z == 5 then 1.68 else 1.43
			local endX = 72 * scale
			place(m, kit.Bridge, o * C(0, 56, z), scale)
			for _, s in signs do
				local h = o * C(s * endX, 55, z) * A(0, -s * pi / 2, 0)
				place(m, kit.House, h, 0.58)
				piece(m, "Landing", h * C(0, -1.5, -2), 31, 3, 30, grove.timber)
				piece(m, "BalconyRim", h * C(0, -1.5, 13), 31, 1, 0.9, gold)
				piece(m, "Trunk", h * C(0, -27, -5), 11, 55, 12, grove.timber)
				for _, l in signs do
					beam(m, "Root", h, V(0, -26, -5), V(11 * l, -2.5, 9), 4, 4, grove.edge)
				end
				place(m, kit.Broadleaf, h * C(14, 0, -9) * A(0, 0.3, 0), 0.98)
				local hanging = o * C(s * 47, 33, z) * A(0, pi, 0)
				lantern(m, hanging, grove, true)
				piece(m, "Suspension", hanging * C(0, 9, 0), 0.7, 9, 0.7, gold)
			end
		end
	end
end

local function terraces(m, o, kit, boss)
	local back = o * C(0, if boss then 42 else 39, if boss then 91 else 143) * A(0, pi, 0)
	dial(m, "SunHouse", back * C(0, 0, -7), 73, 6, basin.wall)
	dial(m, "Bezel", back * C(0, 0, -4), 67, 3.5, gold)
	dial(m, "SunStone", back * C(0, 0, -1.8), 64, 2.3, basin.masonry)
	-- The tilted rays extend 5.85 studs behind the disk at court scale.
	dial(m, "Mount", back * C(0, 0, -12.5), 56, if boss then 16 else 10, basin.wall)
	dial(m, "Stem", back * C(0, 0, 1.8), 32, 5, basin.timber)
	place(m, kit.Disk, back * C(0, 0, 5.5), if boss then 1.52 else 1.35)
	local x = if boss then 73 else 101
	local run = if boss then 180 else 270
	for _, s in signs do
		local channel = o * C(s * x, 0, 0)
		piece(m, "Aqueduct", channel * C(0, 0, 0), 13, 1.5, run, basin.color)
		local water = piece(m, "Water", channel * C(0, 0.84, 0), 12.5, 0.32, run, "33D6EA")
		water.Reflectance = 0.16
		for _, k in signs do
			piece(m, "Coping", channel * C(k * 7, 0, 0), 2, 3, run, basin.masonry)
			piece(m, "Inlay", channel * C(k * 6.3, 1.56, 0), 0.45, 0.25, run, gold)
		end
		for i = -1, 1 do
			local z = run * 0.34 * i
			local spout = channel * C(0, 0, z)
			piece(m, "Fountain", spout * C(9 * s, 4.5, 0), 7, 10, 13, basin.wall)
			piece(m, "Lip", spout * C(5 * s, 9, 0), 12, 2.7, 14, basin.masonry)
			piece(m, "Liner", spout * C(5 * s, 10.4, 0), 11.8, 0.55, 9, basin.color)
			local pane = piece(m, "Cascade", spout * C(-1 * s, 5.7, 0) * A(0, 0, -s * 0.12), 1.42, 10, 9.2, "64D7F5")
			pane.Transparency = 0.22
			pane.Reflectance = 0.15
			piece(m, "Spill", spout * C(-1.7 * s, 1.2, 0), 4, 0.64, 12, "ABF5FF")
		end
	end
end

local function planter(m, f, p, kit, scale)
	piece(m, "Box", f * C(0, 3, 0), 13, 7, 13, p.wall)
	piece(m, "Rim", f * C(0, 6, 0), 14, 2, 14, p.timber)
	piece(m, "Waterline", f * C(0, 7.1, 0), 14.2, 0.5, 14.2, gold)
	local plants = garden()
	local tree = if p == grove then plants.Bower else plants.Palm
	if tree then
		place(m, tree, f * C(0, if p == grove then 8 else 6.8, 0), scale * 0.64)
	else
		place(m, if p == grove then kit.Broadleaf else kit.Palm, f * C(0, 6.8, 0), scale)
	end
	if plants.Fronds then
		place(m, plants.Fronds, f * C(0, 7, 3.4), 1.03)
	end
end

-- The five signal stations sit behind the collision boundary. Their arms
-- progress from a low hold to a raised handoff down the length of the room.
local function signal(m, f, index)
	local p = grove
	piece(m, "SignalBase", f * C(0, 1, 0), 19, 3, 14, p.timber)
	piece(m, "Turret", f * C(0, 3, 0), 14, 1.6, 12, gold)
	piece(m, "Mast", f * C(0, 16, 0), 4, 29, 4, p.edge)
	piece(m, "BeaconCage", f * C(0, 31, 0), 7, 2, 7, p.timber)
	piece(m, "Beacon", f * C(0, 34, 0), 5, 5, 5, "CEF666", glow)
	piece(m, "BeaconCap", f * C(0, 37, 0), 7, 1.2, 7, gold)
	for _, s in signs do
		beam(m, "Stay", f, V(s * 6, 3, 0), V(0, 14, 0), 2.8, 3, p.timber)
		local swing = f * C(0, 22, 3) * A(0, 0, (index - 3) * 0.26)
		piece(m, "SignalArm", swing * C(9 * s, 0, 0), 17, 4.4, 2, p.color)
		piece(m, "SignalRim", swing * C(9 * s, -2.3, 0), 17, 0.56, 2.3, gold)
		for i = 1, 2 do
			piece(m, "ArmStripe", swing * C((10 + i * 2.8) * s, 0, 0), 1.55, 4.6, 2.2, ivory)
		end
		local crate = f * C(s * 12, 4, 5) * A(0, s * 0.22, 0)
		piece(m, "Freight", crate, 9, 8.4, 9, p.edge)
		for _, k in signs do
			piece(m, "Strap", crate * C(k * 3, 0, 0), 1.2, 8.8, 9.5, p.timber)
		end
		dial(m, "Seal", crate * C(0, 0, 4.6), 3, 0.4, gold)
	end
	dial(m, "RelayGear", f * C(0, 22, 4.5), 12, 3, gold)
	dial(m, "Enamel", f * C(0, 22, 6.1), 10.7, 1.2, p.dark)
	seal(m, f * C(0, 22, 7), p, 0.72)
end

-- A sun wheel and its drive shaft power each canal lift. The spokes and
-- broad paddles are separate silhouettes, readable from the central lane.
local function sluice(m, f, index)
	local p = basin
	piece(m, "Footing", f * C(0, 1, 0), 29, 3, 15, p.wall)
	piece(m, "Tile", f * C(0, 2.7, 0), 26, 0.7, 13, p.color)
	for _, s in signs do
		beam(m, "AFrame", f, V(s * 10, 3, 0), V(0, 19, 0), 4, 4, p.timber)
		piece(m, "Housing", f * C(s * 11, 4, 0), 5, 6, 10, p.dark)
		piece(m, "Seal", f * C(s * 11, 7, 0), 5.7, 1.8, 11, gold)
	end
	dial(m, "Shaft", f * C(0, 18, 2), 4, 18, p.dark)
	local wheel = f * C(0, 18, 5.7) * A(0, 0, index * 0.33)
	dial(m, "Wheel", wheel, 22, 5, gold)
	dial(m, "Recess", wheel * C(0, 0, 2.5), 19, 0.8, p.color)
	for i = 1, 8 do
		local b = wheel * A(0, 0, i * pi * 0.25)
		piece(m, "Spoke", b * C(0, 6.6, 3.1), 1.2, 6, 1.4, ivory)
		piece(m, "Paddle", b * C(0, 12, 0), 4, 4, 7, gold)
		piece(m, "PaddleInset", b * C(0, 12, 3.6), 2.5, 2.2, 0.4, p.wall)
	end
	dial(m, "Hub", wheel * C(0, 0, 3.8), 8.3, 1.8, p.dark)
	dial(m, "Axle", wheel * C(0, 0, 5), 5.5, 1.4, gold)
end

-- Yard station stencil. All the marks are paint below attack warnings.
local digits = { "abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd" }
local segments = {
	a = { 0, 3.2 },
	b = { 1.9, 1.6 },
	c = { 1.9, -1.6 },
	d = { 0, -3.2 },
	e = { -1.9, -1.6 },
	f = { -1.9, 1.6 },
	g = { 0, 0 },
}

local function mark(m, f, p, index)
	local mat = piece(m, "StationTile", f * C(0, 0.025, 0), 35, 0.022, 27, p.tile)
	mat.Transparency = if p == grove then 0.20 else 0.12
	mat.Reflectance = 0.055
	for i, v in { 0, index } do
		for key in digits[v + 1]:gmatch(".") do
			local seg = segments[key]
			local flat = seg[1] == 0
			piece(
				m,
				"Stencil",
				f * C(-seg[1] + (1.5 - i) * 5.85, 0.073, seg[2] - 8),
				if flat then 4.44 else 0.83,
				0.025,
				if flat then 0.83 else 3.2,
				p.print
			)
		end
	end
	for _, s in signs do
		piece(m, "Stripe", f * C(s * 17.5, 0.049, 0), 0.6, 0.023, 27, p.print)
		piece(m, "Stripe", f * C(0, 0.05, s * 13.5), 35, 0.024, 0.6, p.print)
		for _, k in signs do
			piece(m, "Bracket", f * C(s * 15.2, 0.07, k * 13.5), 5.5, 0.023, 0.82, gold)
			piece(m, "Bracket", f * C(s * 17.5, 0.07, k * 11.2), 0.82, 0.023, 5.5, gold)
		end
		for i = 1, 3 do
			piece(m, "Hash", f * C(s * (8 + i * 2), 0.055, -8) * A(0, -s * 0.39, 0), 0.94, 0.024, 3.55, p.print)
		end
	end
end

local function plaza(m, o, p, boss, kit, floor)
	local w, d = if boss then 120 else 184, if boss then 108 else 210
	local r = if boss then 112 else 156
	for x = -math.floor(w / 24), math.floor(w / 24) do
		piece(m, "Joint", o * C(x * 12, 0.01, 0), 0.071, 0.016, d, p.lines)
	end
	for z = -math.floor(d / 24), math.floor(d / 24) do
		piece(m, "Joint", o * C(0, 0.009, z * 12), w, 0.016, 0.071, p.lines)
	end
	for _, s in signs do
		-- The aprons step down just outside the collision rail.
		local apron = if p == grove then "35544B" else "BE8453"
		piece(m, "Verge", o * C((r + w / 2) * 0.5 * s, -0.5, 0), r - w / 2, 0.55, 2 * r, apron)
		piece(m, "Verge", o * C(0, -0.5, (r + d / 2) * 0.5 * s), w, 0.55, r - d / 2, apron)
		piece(m, "Border", o * C((w / 2 - 2) * s, 0.025, 0), 1, 0.045, d, gold)
		if not boss then
			piece(m, "Track", o * C(15 * s, 0.027, 0), 0.82, 0.04, d, gold)
			piece(m, "TrackEdge", o * C(16.3 * s, 0.024, 0), 1.45, 0.04, d, p.color)
			for i = -9, 9 do
				local width = if i % 3 == 0 then 3.2 else 1.34
				piece(m, "Ruler", o * C(s * (14.44 - width / 2), 0.043, i * 10), width, 0.032, 0.52, p.print)
			end
			for _, z in { -72, -24, 25, 73 } do
				for j = 0, 1 do
					piece(
						m,
						"Pace",
						o * C(2.95 * s, 0.052, z - 3 * j) * A(0, s * 0.45, 0),
						6.65,
						0.028,
						1.06,
						if j == 0 then p.print else p.tile
					)
				end
			end
		else
			for _, k in signs do
				piece(m, "PrizeCorner", o * C(11 * s, 0.028, -8 + k * 13), 6, 0.036, 0.7, gold)
				piece(m, "PrizeCorner", o * C(14 * s, 0.028, -8 + k * 10), 0.7, 0.036, 6, gold)
			end
		end
		local x = if boss then 88 else 129
		for _, z in signs do
			planter(m, o * C(x * s, 0, z * (if boss then 58 else 99)) * A(0, s * z * 0.9, 0), p, kit, 1.4)
		end
	end
	if boss then
		return
	end
	for i = 1, 5 do
		local marker = floor:FindFirstChild("Pack" .. i)
		if not marker then
			continue
		end
		local pos = o:PointToObjectSpace(marker.WorldPosition)
		local s = math.sign(pos.X)
		local bay = Instance.new("Model")
		bay.Name = (if p == grove then "SignalPost" else "CanalLift") .. i
		-- Align the tile to the actual group spread, not just the first actor.
		local offset = if i <= 3 then 7 else 3.5
		mark(bay, o * C(pos.X + s * offset, 0, pos.Z), p, i)
		local x = if p == grove then 110 else 127
		local f = o * C(s * x, 0, pos.Z) * A(0, pi + s * 1.08, 0)
		if p == grove then
			signal(bay, f, i)
		else
			sluice(bay, f, i)
		end
		bay.Parent = m
	end
end

function Rooms.Build(model, origin, boss, zoneKey, kit, floor)
	assert(zoneKey == "RelayGrove" or zoneKey == "SunwellBasin", "Unknown tower room")
	local p = if zoneKey == "RelayGrove" then grove else basin
	local radius, height, count = if boss then 112 else 156, if boss then 94 else 80, if boss then 4 else 6
	local shell = Instance.new("Model")
	shell.Name = if p == grove then "BridgeVillage" else "SolarTerraces"
	shell.WorldPivot = origin
	local plants = garden()
	for side = 0, 3 do
		local face = origin * A(0, side * pi / 2, 0) * C(0, 0, -radius)
		facade(shell, face, p, kit, side, boss, radius, height, count, plants)
	end
	overhead(shell, origin, p, boss, radius, height, count)
	if p == grove then
		village(shell, origin, kit, boss)
	else
		terraces(shell, origin, kit, boss)
	end
	for _, s in signs do
		local x = if boss then 46 else 53
		local z = if boss then 65 else 121
		local flag = origin * C(x * s, height - 26, z) * A(0, pi, 0)
		banner(shell, flag, p)
		piece(shell, "Suspension", flag * C(0, 20, 0), 0.85, 13, 0.85, gold)
		if not boss then
			local near = origin * C(s * 99, 52, 4) * A(0, pi + s * 0.32, 0)
			banner(shell, near, p)
			piece(shell, "Hanger", near * C(0, 20.5, 0), 1.25, 14, 1.25, p.timber)
		end
	end
	plaza(shell, origin, p, boss, kit, floor)
	shell.Parent = model
	return shell
end

return Rooms
