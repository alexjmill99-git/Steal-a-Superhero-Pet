--!nonstrict
-- ZoneLife 4x4 Niagara bakes, with shared 8x8 Niagara elements from CosmeticArt.
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local art = require(shared:WaitForChild("CosmeticArt")).Fx
local buildGrid = require(script.Parent:WaitForChild("TerraceGrid"))
local sheets = {
	Leaf = "rbxassetid://109061735057883",
	Butterfly = "rbxassetid://110407071964252",
	Seed = "rbxassetid://112631133503674",
	Gust = "rbxassetid://139667302738396",
	Ripple = "rbxassetid://76539475030060",
	Snow = "rbxassetid://96938868027265",
	Heat = "rbxassetid://125038593277320",
	Arc = "rbxassetid://138142497009734",
	Comet = "rbxassetid://139058514231799",
	Ribbon = "rbxassetid://114609067627686",
	Feather = "rbxassetid://136327927404829",
	Shaft = "rbxassetid://114412729602233",
	Shade = "rbxassetid://130240564416614",
	Flame = "rbxassetid://114616655779884",
}
local v = Vector3.new
local nr = NumberRange.new
local key = NumberSequenceKeypoint.new
local up = v(0, 1, 0)
local random = Random.new()
-- Increase motion at the landmark or skyline. Keep the original ground mist
-- and reduced-effects budgets. Values are width, density or burst frequency.
local accents = {
	DriftingLeaves = { 1.25, 1.5 },
	GardenVisitors = { 1.22, 1.55 },
	Dandelion = { 1.32, 1.55 },
	WindLines = { 1.45, 1.85 },
	Spray = { 1.36, 1.5 },
	Fireflies = { 1.18, 1.4 },
	BrookRipples = { 1.36, 1.42 },
	Mirage = { 1.55, 1.55 },
	PoolGlints = { 1.36, 1.6 },
	Snowfall = { 1.2, 1.34 },
	SnowDrift = { 1.2, 1.6 },
	IceGlints = { 1.25, 1.55 },
	Embers = { 1.58, 1.85 },
	Thermal = { 1.45, 1.5 },
	LavaBlisters = { 1.3, 1.55 },
	ChemicalBubbles = { 1.25, 1.58 },
	Vapor = { 1.29, 1.32 },
	TowerFlame = { 1.65, 1.4 },
	PassingShadow = { 1.2, 1.35 },
	LightVeil = { 1.42, 1.45 },
	ShootingStar = { 1.42, 1.88 },
	Stardust = { 1.28, 1.4 },
	Sunshafts = { 1.28, 1.34 },
	Feathers = { 1.27, 1.58 },
	LuminousDust = { 1.2, 1.35 },
}
local function build(index, folder)
	local streams = {}
	local grid
	-- Width is the rendered width in studs. Density is particles per second.
	-- Pulses use a randomized interval in place of steady emission.
	local function source(name, shape, pos, span, velocity, width, life, density, color, alpha, opts)
		local o = opts or {}
		local anchor = Instance.new("Part")
		anchor.Name = name
		anchor.Transparency = 1
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanTouch = false
		anchor.CanQuery = false
		anchor.CastShadow = false
		anchor.Size = span
		local axis = if velocity.Magnitude > 0 then velocity.Unit else up
		local right = if math.abs(axis.X) > 0.95 then v(0, 0, 1) else v(1, 0, 0)
		local back = right:Cross(axis).Unit
		anchor.CFrame = CFrame.fromMatrix(pos, axis:Cross(back), axis, back)
		local fx = Instance.new("ParticleEmitter")
		fx.Name = shape
		fx.Enabled = false
		fx.Texture = sheets[shape] or art[shape]
		fx.FlipbookLayout = if sheets[shape]
			then Enum.ParticleFlipbookLayout.Grid4x4
			else Enum.ParticleFlipbookLayout.Grid8x8
		if o.loop then
			fx.FlipbookMode = Enum.ParticleFlipbookMode.Loop
			fx.FlipbookFramerate = nr(o.loop)
			fx.FlipbookStartRandom = true
		else
			fx.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		end
		local function size(w)
			return NumberSequence.new({
				key(0, w * (o.grow and 0.18 or 0.48)),
				key(0.7, w * 0.5),
				key(1, w * (o.grow and 0.63 or 0.46)),
			})
		end
		local accent = accents[name]
		fx.Size = size(width)
		fx.Color = ColorSequence.new(Color3.fromHex(color))
		fx.Transparency =
			NumberSequence.new({ key(0, 1), key(0.16, 1 - alpha), key(0.62, 1 - alpha * 0.86), key(1, 1) })
		fx.LightEmission = o.light or 0.12
		fx.LightInfluence = 0
		fx.Speed = nr(velocity.Magnitude * 0.8, velocity.Magnitude)
		fx.Acceleration = o.gravity or Vector3.zero
		fx.Lifetime = nr(life * 0.86, life)
		fx.Rotation = nr(o.tilt or 0)
		fx.RotSpeed = nr(-(o.spin or 0), o.spin or 0)
		fx.SpreadAngle = Vector2.new(o.spread or 0, o.spread or 0)
		if o.flat then
			fx.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		end
		if shape == "Comet" then
			fx.Orientation = Enum.ParticleOrientation.VelocityParallel
			fx.Rotation = nr(0)
		end
		if o.shadow then
			fx.LockedToPart = true
			fx.LightEmission = 0
		end
		fx.Rate = density
		fx.Parent = anchor
		anchor.Parent = folder
		table.insert(streams, {
			emitter = fx,
			position = pos,
			cutoff = o.range or 158,
			rate = density,
			base = fx.Size,
			large = accent and size(width * accent[1]),
			boost = if accent then accent[2] else 1,
			period = o.period,
			untilPulse = if o.period then random:NextNumber(1, o.period / (if accent then accent[2] else 1)) else 0,
			detail = o.detail,
			shadow = o.shadow,
			active = false,
		})
	end
	local point = v(0.2, 0.2, 0.2)
	local function shine(name, pos, color)
		source(name, "sparkle", pos, v(7, 2, 5), up * 0.42, 2.6, 1.7, 2, color, 0.98, { light = 0.36 })
	end
	local function dust(name, pos, color)
		source(name, "smoke", pos, v(7, 3, 6), v(6, 0.35, 2), 12, 3, 2.3, color, 0.35, { grow = true, spread = 8 })
	end
	local function embers(pos)
		source("Embers", "glow", pos, v(5, 1, 4), v(1, 7, 0), 1, 2, 6, "FFAA51", 1, { spread = 18, light = 0.66 })
	end
	if index == 0 then
		for _, s in { -1, 1 } do
			for _, z in { 89, 145, 201 } do
				source(
					"Pollen",
					"glow",
					v(s * 63, 6, z),
					v(46, 8, 32),
					v(0.4, 0.85, 0.2),
					0.68,
					4.5,
					4,
					"FFF7A7",
					0.91,
					{ spread = 34 }
				)
				source(
					"DriftingLeaves",
					"Leaf",
					v(s * 89, 17, z),
					v(17, 4, 26),
					v(-s * 2, -3, 1),
					1.4,
					5,
					1.6,
					"A3DB52",
					0.91,
					{ loop = 9, spin = 70, spread = 18 }
				)
				source(
					"GardenVisitors",
					"Butterfly",
					v(s * 49, 5, z + 6),
					v(2, 1, 3),
					v(s * 3, 0.95, 1),
					1.85,
					4,
					0.4,
					"FFFDF0",
					1,
					{ loop = 24, period = 9, tilt = s * 17, detail = true }
				)
			end
		end
	elseif index == 1 then
		for _, s in { -1, 1 } do
			for _, z in { 302, 378, 440 } do
				source(
					"Dandelion",
					"Seed",
					v(s * 53, 3, z),
					v(24, 4, 22),
					v(2, 1.5, 1),
					1,
					4.8,
					2,
					"FFFFE2",
					0.95,
					{ spin = 30, spread = 23 }
				)
				source(
					"WindLines",
					"Gust",
					v(s * 61, 8, z),
					v(5, 5, 12),
					v(9, 0.4, 2),
					12,
					2.1,
					0.55,
					"FCFFDE",
					0.58,
					{ detail = true }
				)
			end
		end
	elseif index == 2 then
		for i = 0, 2 do
			source(
				"Spray",
				"smoke",
				v(96 - i * 4, 29 - i * 13, 649),
				v(14, 1, 4),
				v(-2, 2, 0),
				9,
				2.3,
				6,
				"C7FFFE",
				0.66,
				{ spread = 28, grow = true }
			)
		end
		for _, x in { -68, -33, 40, 80 } do
			source(
				"BrookRipples",
				"Ripple",
				v(x, 0.27, if x < 0 then 652 else 654),
				point,
				up * 0.06,
				6,
				2.6,
				0.54,
				"C1FFFF",
				0.9,
				{ flat = true }
			)
		end
		for _, s in { -1, 1 } do
			for _, z in { 620, 710, 805 } do
				source(
					"Fireflies",
					"glow",
					v(55 * s, 6, z),
					v(30, 7, 38),
					up,
					1.45,
					3.5,
					5,
					"F7FF64",
					1,
					{ spread = 68, light = 0.46 }
				)
				source(
					"Canopy",
					"Leaf",
					v(61 * s, 16, z),
					v(24, 2, 27),
					v(1, -3, 0),
					1.45,
					5,
					2,
					"D6DC4D",
					0.98,
					{ loop = 10, spin = 66, spread = 22 }
				)
			end
		end
	elseif index == 3 then
		shine("PoolGlints", v(-58, 0.48, 1052), "EBFFFF")
		for i = 0, 4 do
			local s = if i % 2 == 0 then 1 else -1
			local z = 1041 + i * 72
			dust("SandRoll", v(68 * s, 2, z), "DCAC67")
			source(
				"Mirage",
				"Heat",
				v(81 * s, 7, z + 18),
				v(9, 2, 2),
				up,
				15,
				3,
				1,
				"FFE8B3",
				0.23,
				{ loop = 8, detail = true }
			)
		end
	elseif index == -26 then
		-- Reuse the authored ZoneLife Snow Niagara system, confined to campus.
		for x = -132,132,66 do
			for z = 8,228,55 do
 if x*x + (z-121)^2 > 164^2 then continue end
				source("Snowfall", "Snow", v(x,28,z), v(66,7,55), v(0,-5.4,0),
					0.805,5.6,21,"F5FCFF",0.76,{loop=8,spin=28,spread=7,range=138,gravity=v(0.32,0,0)})
			end
		end
	elseif index == 4 then
		for i = 0, 5 do
			local z = 1639 + 68 * i
			source(
				"Snowfall",
				"Snow",
				v(0, 27, z),
				v(169, 12, 66),
				v(0.95, -5, 0.6),
				0.8,
				5.1,
				23,
				"ECFCFF",
				0.94,
				{ loop = 8, spin = 24, spread = 9 }
			)
			source(
				"SnowDrift",
				"smoke",
				v(i % 2 == 0 and -83 or 62, 3, z),
				v(6, 3, 5),
				v(10, 1.2, 0),
				14,
				2.4,
				3,
				"DAF3FF",
				0.54,
				{ period = 7, grow = true, detail = true }
			)
		end
		for _, p in { v(-30, 4, 1630), v(47, 6, 1689), v(-61, 6, 1793), v(50, 6, 1896), v(-64, 6, 2000) } do
			shine("IceGlints", p, "ACFFFF")
		end
	elseif index == 5 then
		for _, p in
			{ v(-105, 8, 2266), v(-105, 9, 2359), v(-105, 9, 2451), v(-84, 81, 2630), v(105, 9, 2497), v(105, 8, 2405) }
		do
			embers(p)
			source(
				"Exhaust",
				"smoke",
				p,
				v(5, 1, 5),
				v(1, 6, 0.4),
				17,
				3,
				4,
				"817579",
				0.64,
				{ grow = true, range = 230 }
			)
			source(
				"Thermal",
				"Heat",
				p + up * 4,
				v(3, 1, 3),
				up * 2,
				14,
				2,
				1.2,
				"FFBF75",
				0.34,
				{ loop = 11, detail = true }
			)
		end
		for _, p in { v(-105, 2, 2266), v(-105, 2, 2359), v(-105, 2, 2451) } do
			source("LavaBlisters", "bubble", p, v(4, 1, 3), up * 1.9, 3, 1.4, 2, "FF8225", 1, { light = 0.48 })
		end
	elseif index == 6 then
		for _, p in
			{
				v(-87, 1.6, 2951),
				v(-87, 1.6, 3033),
				v(-87, 1.6, 3171),
				v(87, 1.6, 2961),
				v(87, 1.6, 3033),
				v(87, 1.6, 3113),
				v(87, 1.6, 3203),
			}
		do
			source("ChemicalBubbles", "bubble", p, v(6, 1, 5), up * 1.2, 3.8, 2.1, 4, "C3FF57", 0.98)
		end
		for _, p in
			{ v(95, 9, 2917), v(-95, 8, 2993), v(95, 9, 3069), v(-94, 9, 3135), v(95, 9, 3173), v(-95, 8, 3207) }
		do
			source("Vapor", "smoke", p, v(4, 1, 4), up * 3.2, 11, 3.5, 3, "95E951", 0.54, { grow = true, spread = 15 })
			source("Condensate", "bubble", p, point, -up * 5, 1.5, 1.55, 3, "B8FE58", 1, { gravity = -up * 1.5 })
		end
	elseif index == 7 then
		grid = buildGrid(folder, sheets.Arc)
		source(
			"DistantLightning",
			"Arc",
			v(125, 78, 3840),
			point,
			Vector3.zero,
			77,
			0.84,
			1,
			"C3DCFF",
			0.75,
			{ tilt = 77, period = 6, range = 325, detail = true }
		)
	elseif index == 8 then
		for _, p in
			{
				v(-133, 38, 4184),
				v(133, 42, 4289),
				v(-133, 42, 4365),
				v(133, 40, 4470),
				v(-133, 40, 4547),
				v(70, 7, 4242),
				v(-70, 7, 4388),
				v(70, 7, 4536),
			}
		do
			embers(p)
			source("TowerFlame", "Flame", p, point, up * 1.4, 6, 1.35, 2, "FFFFFF", 0.96, { loop = 18, range = 210 })
		end
		for i = 0, 4 do
			local p = v(if i % 2 == 0 then -89 else 61, 1.7, 4210 + i * 80)
			dust("StoneDust", p, "C7AC83")
			source(
				"PassingShadow",
				"Shade",
				v(p.X, 0.22, p.Z),
				point,
				up * 0.01,
				30,
				6,
				0.33,
				"202C42",
				0.25,
				{ flat = true, gravity = Vector3.zero, period = 14, detail = true, shadow = true }
			)
		end
	elseif index == 9 then
		for _, s in { -1, 1 } do
			for _, z in { 4885, 5020, 5164 } do
				source(
					"Stardust",
					"sparkle",
					v(68 * s, 14, z),
					v(53, 14, 66),
					up * 1.6,
					2.8,
					2.5,
					5,
					"D4B3FF",
					0.98,
					{ spread = 46, light = 0.38 }
				)
				source(
					"LightVeil",
					"Ribbon",
					v(s * 106, 54, z),
					v(3, 5, 3),
					up,
					64,
					7,
					0.3,
					"E4C2FF",
					0.73,
					{ loop = 5, range = 274 }
				)
			end
		end
		source(
			"ShootingStar",
			"Comet",
			v(92, 84, 5123),
			v(2, 9, 6),
			v(-77, -17, 4),
			35,
			2.1,
			1,
			"FFEAAB",
			1,
			{ tilt = -12, period = 12, range = 364, detail = true }
		)
	elseif index == 10 then
		for _, z in { 5550, 5658, 5760, 5860 } do
			for _, s in { -1, 1 } do
				source(
					"Feathers",
					"Feather",
					v(s * 64, 27, z),
					v(32, 4, 37),
					v(2, -4, 0),
					2.9,
					6.2,
					2.3,
					"FFFFFF",
					1,
					{ loop = 7, spin = 42, spread = 16 }
				)
				source(
					"LuminousDust",
					"glow",
					v(s * 75, 8, z),
					v(26, 12, 44),
					up * 2,
					1.8,
					3.3,
					4,
					"FFD668",
					1,
					{ light = 0.4, spread = 26 }
				)
				source(
					"Sunshafts",
					"Shaft",
					v(s * 108, 41, z),
					v(11, 3, 6),
					up * 0.3,
					73,
					6,
					0.56,
					"FFF2A7",
					0.77,
					{ loop = 5, range = 245 }
				)
			end
		end
	end
	return function(camera, dt, quality)
		if grid then
			grid(camera, dt, quality)
		end
		for _, row in streams do
			local fx = row.emitter
			local enabled = quality > 0
				and (quality >= 0.6 or not row.detail)
				and (camera - row.position).Magnitude < row.cutoff * (if quality < 0.6 then 0.77 else 1)
			if enabled then
				local boost = if quality >= 1 then row.boost elseif quality >= 0.6 then math.min(row.boost, 1.15) else 1
				if row.quality ~= quality then
					if row.large then
						fx.Size = if quality >= 0.6 then row.large else row.base
					end
					if not row.period then
						fx.Rate = row.rate * quality * boost
					end
					row.quality = quality
				end
				if row.shadow then
					fx.Parent.Position = row.position + v(13 * math.sin(os.clock() * 0.32 + row.position.Z), 0, 0)
				end
				if row.period then
					row.untilPulse -= dt
					if row.untilPulse <= 0 then
						fx:Emit(math.max(1, math.floor(row.rate * quality)))
						row.untilPulse = random:NextNumber(0.8, 1.35) * row.period / boost
					end
				else
					fx.Enabled = true
				end
			elseif row.active then
				fx.Enabled = false
				fx:Clear()
			end
			row.active = enabled
		end
	end
end
return build
