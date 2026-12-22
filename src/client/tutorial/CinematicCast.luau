-- The Sunken Bell. Built client-side in an isolated region for the lifetime of the film.
local Cast = {
	Roles = {
		Rapierfin = { id = "L02", rig = "RapierfinRig", scale = 1.15 },
		Stillwind = { id = "L03", rig = "StillwindRig", scale = 1.25 },
	},
}
local v, cf, rgb, rot = Vector3.new, CFrame.new, Color3.fromHex, CFrame.Angles
local roof, red, brass, slate = "142039", "A43128", "DB8842", "304561"
local glow, stone, wood = Enum.Material.Neon, Enum.Material.Slate, Enum.Material.Wood

function Cast.Flood(origin)
	local terrain = workspace.Terrain
	local region = Region3.new(origin - v(120, 16, 120), origin + v(120, 4, 120))
	local materials, occupancy = terrain:ReadVoxels(region, 4)
	local color, wave, speed = terrain.WaterColor, terrain.WaterWaveSize, terrain.WaterWaveSpeed
	local transparency, reflection = terrain.WaterTransparency, terrain.WaterReflectance
	terrain.WaterColor, terrain.WaterWaveSize, terrain.WaterWaveSpeed = rgb("107699"), 0.38, 17
	terrain.WaterTransparency, terrain.WaterReflectance = 0.22, 0.68
	terrain:FillBlock(cf(origin - v(0, 8, 0)), v(240, 16, 240), Enum.Material.Water)
	return function()
		terrain:WriteVoxels(region, 4, materials, occupancy)
		terrain.WaterColor, terrain.WaterWaveSize, terrain.WaterWaveSpeed = color, wave, speed
		terrain.WaterTransparency, terrain.WaterReflectance = transparency, reflection
	end
end

function Cast.Build(stage, origin)
	local court = Instance.new("Model")
	court.Name = "SunkenBell"
	local rng = Random.new(84)
	local function build(name, frame, size, color, material, shape)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.Name, p.Size, p.CFrame = name, size, frame + origin
		p.Color, p.Material = rgb(color), material or stone
		if shape then
			p.Shape = shape
		end
		p.CastShadow = false
		p.Parent = court
		return p
	end
	local function lamp(frame, scale, lit)
		local p = build("Lantern", frame, v(1.65, 1.45, 1.45) * scale, "FF8835", glow, Enum.PartType.Ball)
		for _, side in { -1, 1 } do
			build("Cap", frame * cf(0, side * 0.72 * scale, 0), v(0.95, 0.18, 0.95) * scale, brass)
		end
		if lit then
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = rgb("FF7334"), 17, 2.1
			light.Parent = p
		end
	end
	-- A brass-edged stepped island, with three lines of flooded steps.
	for i = 0, 4 do
		build(
			"Dais",
			cf(16, -1 + i * 0.29, 0) * rot(0, 0, math.pi / 2),
			v(0.49, 25 - i * 2.2, 25 - i * 2.2),
			if i == 3 then brass else slate,
			stone,
			Enum.PartType.Cylinder
		)
	end
	for i = 1, 16 do
		local base = cf(16, 0, 0) * rot(0, i * math.pi / 8, 0) * cf(0, 0, -7.5)
		build("Inlay", base * cf(0, 0.46, 0), v(2.65, 0.05, 0.24), brass, Enum.Material.Metal)
	end
	-- The eclipsed sun is framed by the main gate. Two offset discs leave a burning crescent.
	local disc = cf(-9, 43, -142) * rot(0, math.pi / 2, 0)
	build("Solar rim", disc, v(1.2, 75, 75), "FF793C", glow, Enum.PartType.Cylinder)
	build("Corona", disc * cf(-0.72, 0, 0), v(0.5, 72, 72), "FFD991", glow, Enum.PartType.Cylinder)
	build(
		"Eclipse",
		disc * cf(-1.3, 3, 2),
		v(0.5, 67, 67),
		"392A4B",
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	for i = 1, 36 do
		local angle = i * math.pi / 18
		local h = rng:NextNumber(21, 70)
		if math.cos(angle) > 0.82 then
			h *= 0.28
		end
		local base = rot(0, angle, 0) * cf(0, 0, -rng:NextNumber(90, 116))
		build("Needle", base * rot(0, 0, rng:NextNumber(-0.36, 0.36)), v(26, h * 2, 23), "263653", Enum.Material.Rock)
	end
	-- Broad, upturned eaves over tapering, open lantern galleries.
	local function eave(base, w, d)
		build("Beam", base, v(w, 1.25, d), roof)
		build("Gilt", base * cf(0, -0.7, 0), v(w, 0.22, d), brass, Enum.Material.Metal)
		for _, sign in { -1, 1 } do
			local tip = base * cf(sign * w * 0.59, w * 0.03, 0) * rot(0, 0, sign * 0.32)
			build("Flying eave", tip, v(w * 0.2, 1.26, d), roof)
			build("Gilt tip", tip * cf(0, -0.7, 0), v(w * 0.2, 0.22, d), brass)
		end
	end
	for i, entry in { { -47, -64, 6 }, { 38, -63, 5 }, { -72, -15, 4 }, { 67, -6, 7 }, { -60, 35, 3 }, { 62, 38, 3 } } do
		local tower = cf(entry[1], 0, entry[2]) * rot(0, if i % 2 == 0 then -0.48 else 0.43, 0)
		build("Foundation", tower, v(25, 11, 25), slate)
		for j = 1, entry[3] do
			local floor = tower * cf(0, 4 + j * 8, 0)
			local w = 24 - j * 1.8
			build("Gallery", floor * cf(0, -4, 0), v(w - 3, 8, w - 3), red, wood)
			build(
				"Paper",
				floor * cf(0, -3.4, 0),
				v(w - 2.8, 3.6, w - 2.8),
				if (j + i) % 3 == 0 then "AA5124" else "65342B",
				glow
			)
			for _, angle in { 0, if i % 2 == 0 then -math.pi / 2 else math.pi / 2 } do
				local face = floor * rot(0, angle, 0) * cf(0, -3.4, (w - 2.6) / 2)
				build("Rail", face * cf(0, 0.6, 0), v(w - 3, 0.23, 0.22), roof)
				for k = -2, 2 do
					build("Screen", face * cf(k * (w - 4) / 6, 0, 0), v(0.32, 3.9, 0.24), roof)
				end
			end
			for _, k in { -1, 1 } do
				for _, m in { -1, 1 } do
					build("Column", floor * cf(k * (w / 2 - 1), -4, m * (w / 2 - 1)), v(1.5, 8, 1.5), roof)
				end
			end
			eave(floor, w, w + 1)
		end
		local spire = tower * cf(0, entry[3] * 8 + 9, 0)
		build("Finial", spire, v(0.8, 12, 0.8), brass)
		lamp(spire * cf(0, 4, 0), 1.7, false)
	end
	for _, entry in { { 0, -47, 1, 0 }, { -43, -4, 0.62, 1.35 }, { 46, -12, 0.74, -1.25 } } do
		local base = cf(entry[1], 0, entry[2]) * rot(0, entry[4], 0)
		local scale = entry[3]
		for _, sign in { -1, 1 } do
			local post = base * cf(sign * 21 * scale, 0, 0)
			build("Pillar", post * cf(0, 17 * scale, 0), v(4, 40, 4) * scale, red, wood)
			for _, y in { 2, 5, 29, 34 } do
				build("Collar", post * cf(0, y * scale, 0), v(4.7, 1, 4.7) * scale, brass)
			end
			build("Stone foot", post, v(7, 8, 7) * scale, slate)
			lamp(post * cf(-sign * 4 * scale, 24 * scale, 0), 2.6 * scale, false)
		end
		build("Lintel", base * cf(0, 28 * scale, 0), v(55, 2.5, 3) * scale, red)
		build("Crest", base * cf(0, 32 * scale, 0), v(5, 8, 4) * scale, brass)
		eave(base * cf(0, 36 * scale, 0), 54 * scale, 7 * scale)
	end
	for _, sign in { -1, 1 } do
		for i = 0, 5 do
			local x = sign * (19 + i * 6)
			local z = -28 + i * 1.6
			build("Broken quay", cf(x, 0, z), v(6.1, 3 + i % 3, 10), slate)
			build("Step", cf(x, 0, z + 6), v(6.1, 1.1, 3), roof)
			build("Post", cf(x, 2.5, z + 3), v(1.3, 6, 1.3), red)
			lamp(cf(x, 6.2, z + 3), 1.25, i % 2 == 0)
		end
		for i = 1, 24 do
			local a = rng:NextNumber(1.4, 6)
			build(
				"Reef",
				cf(sign * rng:NextNumber(22, 48), 0, -rng:NextNumber(18, 24)) * rot(i, i * 2, 0.4),
				v(a * 1.8, a, a),
				if i % 3 == 0 then roof else slate,
				Enum.Material.Rock
			)
		end
	end
	local previous
	for i = 1, 21 do
		local x = (i - 11) * 4.6
		local point = v(x, 16 + math.abs(x) * 0.28 + math.sin(i * 0.6) * 3, -35)
		lamp(cf(point), 0.85, false)
		if previous then
			build(
				"Cord",
				CFrame.lookAt((previous + point) / 2, point),
				v(0.1, 0.1, (point - previous).Magnitude),
				brass
			)
		end
		previous = point
	end
	build("Seabed", cf(0, -15, 0), v(230, 3, 230), "145D72", Enum.Material.Sand)
	for i = -6, 4 do
		local base = cf(i * 5, -9, -3) * rot(0, 0, i * 0.12)
		build("Sunken pier", base, v(2.2, 10, 2.2), slate)
		build("Submerged band", base * cf(0, 3.4, 0), v(2.5, 0.34, 2.5), "0D8697", glow)
	end
	local fill = Instance.new("PointLight")
	fill.Brightness, fill.Range, fill.Color = 2, 16, rgb("46EBFF")
	fill.Parent = build("Water light", cf(-10, -11, 8), v(0.1, 0.1, 0.1), "127C92", glow)
	court.Parent = stage
end
return table.freeze(Cast)
