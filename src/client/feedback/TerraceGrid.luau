--!nonstrict
-- Endpoints match conductor.py and the three forks in ZoneLandmarks. The
-- section controller owns the clock and destroys this whole rig on exit.
local art = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("CosmeticArt"))
local v = Vector3.new
local up = Vector3.yAxis
local key = NumberSequenceKeypoint.new
local origin = v(0, 32, 3731)
local ice = ColorSequence.new(Color3.fromHex("D9FFFF"))
local blue = ColorSequence.new(Color3.fromHex("2195FF"))
local faint, lit = NumberSequence.new(0.54), NumberSequence.new(0.04)

local function pulse(parent, name, texture, width, life, arc)
	local fx = Instance.new("ParticleEmitter")
	fx.Name = name
	fx.Texture = texture
	fx.Enabled = false
	fx.Rate = 0
	fx.LightInfluence = 0
	fx.LightEmission = 0.46
	fx.Color = ColorSequence.new(Color3.fromHex(if arc then "81E4FF" else "4CB6FF"))
	fx.FlipbookLayout = if arc then Enum.ParticleFlipbookLayout.Grid4x4 else Enum.ParticleFlipbookLayout.Grid8x8
	fx.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	fx.Lifetime = NumberRange.new(life)
	fx.Speed = NumberRange.new(if arc then 0.04 else 0)
	fx.Size = NumberSequence.new(width * 0.5)
	fx.Transparency = NumberSequence.new({ key(0, 1), key(0.12, 0.06), key(0.55, 0.13), key(1, 1) })
	if arc then
		fx.Orientation = Enum.ParticleOrientation.VelocityParallel
		fx.Squash = NumberSequence.new(-0.33)
	else
		fx.ZOffset = math.min(width * 0.18, 2.8)
		fx.Rotation = NumberRange.new(-180, 180)
	end
	fx.Parent = parent
	return fx
end

local function strand(parent, a, b, halo)
	local beam = Instance.new("Beam")
	beam.Name = if halo then "Plasma" else "Current"
	beam.Enabled = false
	beam.Attachment0, beam.Attachment1 = a, b
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Color = if halo then blue else ice
	beam.LightInfluence = 0
	beam.LightEmission = if halo then 0.52 else 0.16
	beam.Transparency = if halo then NumberSequence.new(0.62) else lit
	beam.Parent = parent
	return beam
end

return function(folder, arcTexture)
	local carrier = Instance.new("Part")
	carrier.Name = "TeslaGrid"
	carrier.Transparency = 1
	carrier.Size = v(0.2, 0.2, 0.2)
	carrier.Position = origin
	carrier.Anchored = true
	carrier.CanCollide = false
	carrier.CanTouch = false
	carrier.CanQuery = false
	carrier.CastShadow = false
	carrier.Parent = folder
	local function point(pos)
		local a = Instance.new("Attachment")
		a.Position = pos - origin
		a.Parent = carrier
		return a
	end
	local nodes, links = {}, {}
	local function terminal(pos, diameter)
		local a = point(pos)
		a.Name = "Terminal"
		local scale = diameter or (if pos.Y > 45 then 23 elseif pos.Y > 14 then 13 else 7)
		local node = {
			pos = pos,
			pin = a,
			glow = pulse(a, "Corona", art.Fx.glow, scale, 1.1),
			spark = pulse(a, "Snap", art.Fx.sparkle, scale * 0.82, 0.72),
			countdown = 0,
			active = false,
		}
		table.insert(nodes, node)
		return node
	end
	local function connect(first, last, weight, tine)
		local delta = last.pos - first.pos
		local length = delta.Magnitude
		local mid = (last.pos + first.pos) / 2
		local steps = math.clamp(math.ceil(length / 4), 4, 11)
		local bends, beams = {}, {}
		local pin = first.pin
		local sideways = delta.Unit:Cross(up).Unit
		for j = 1, steps do
			local nextPin = last.pin
			if j < steps then
				local u = j / steps
				local lift = math.sqrt(math.sin(u * math.pi)) * math.min(1, length / 31)
				local pos = first.pos + delta * u + up * lift * 3
				nextPin = point(pos)
				table.insert(bends, { pin = nextPin, rest = pos - origin, amount = lift })
			end
			table.insert(
				beams,
				{ core = strand(carrier, pin, nextPin, false), halo = strand(carrier, pin, nextPin, true) }
			)
			pin = nextPin
		end
		-- Secondary Niagara forks break away from the anchored 3D path.
		local center = point(mid)
		center.CFrame = CFrame.fromMatrix(mid - origin, sideways, delta.Unit)
		table.insert(links, {
			mid = mid,
			axis = delta.Unit,
			side = sideways,
			weight = weight,
			tine = tine,
			beams = beams,
			bends = bends,
			arc = pulse(center, "Branch", arcTexture, length, 0.68, true),
			length = length,
			countdown = 0,
			active = false,
			seed = #links + 1,
		})
	end

	local rows = {}
	for _, side in { -1, 1 } do
		local row = {}
		rows[side] = row
		for j = 0, 6 do
			local h = 27.45 + (j * 5 + (if side > 0 then 3 else 0)) % 10
			local mast = terminal(v(side * 114.5, h, 3517 + (j + 0.5) * 428 / 7 + side * 9))
			-- Send the west rail over the harp supports, clear of the solid bases.
			if j > 0 and not (side == -1 and j >= 2 and j <= 4) then
				connect(row[j], mast, 0.84)
			end
			row[j + 1] = mast
		end
	end
	local west, east = rows[-1], rows[1]
	local forks = {}
	for i, z in { 3623, 3651, 3671, 3699, 3719, 3747 } do
		local tip = terminal(v(-111, if i == 3 or i == 4 then 68 else 58, z))
		forks[i] = tip
		if i > 1 then
			connect(forks[i - 1], tip, if i % 2 == 0 then 1.55 else 1.12)
		end
	end
	connect(west[2], forks[1], 1.08)
	connect(west[3], forks[2], 0.84)
	connect(west[4], forks[5], 0.84)
	connect(forks[6], west[5], 1.08)
	connect(forks[3], terminal(v(-26, 24.45, 3687)), 1.05)
	connect(west[6], terminal(v(-36, 20.45, 3839)), 0.92)
	local crown = terminal(v(-92, 64.512, 3919))
	connect(west[7], crown, 1.35)
	-- Walk a pair of opposing discharges around the eight physical tines.
	for i = 0, 7 do
		local a = math.rad(20 - i * 45)
		local tip = v(-92 - 7.392 * math.cos(a), if i % 2 == 0 then 59.136 else 56.448, 3919 + 7.392 * math.sin(a))
		connect(crown, terminal(tip, 8), 0.54, i % 4)
	end
	for _, feed in
		{
			{ west[1], v(-103.52, 9.92, 3571.91) },
			{ west[2], v(-77, 9.19, 3583.5) },
			{ west[4], v(-105.37, 7.88, 3748.79) },
			{ west[5], v(-105.01, 8.51, 3811.52) },
			{ west[7], v(-77, 8.31, 3876.5) },
			{ east[3], v(105.82, 7.88, 3704.67) },
			{ east[4], v(77, 8.75, 3729.5) },
			{ east[5], v(104.73, 8.92, 3771.06) },
			{ east[5], v(60, 8.75, 3814) },
		}
	do
		connect(feed[1], terminal(feed[2]), 0.59)
	end
	for _, p in { v(31.4, 7.88, 3709), v(25.4, 7.88, 3917) } do
		connect(terminal(p), terminal(p + v(5.2, 1.74, 2)), 0.42)
	end
	for _, p in { v(28, 8.75, 3634), v(24, 8.75, 3764), v(-18.5, 9.19, 3937.5), v(18.5, 9.19, 3937.5) } do
		terminal(p)
	end

	local clock = 0
	return function(eye, dt, quality)
		clock += dt
		local reduced = quality < 0.6
		local reach = if reduced then 145 elseif quality < 1 then 191 else 254
		-- A bright crest travels down the rails without changing the scene light.
		local function surge(pos)
			local phase = (clock * 0.26 - (pos.Z - 3517) / 222 + (if pos.X > 0 then 0.4 else 0)) % 1
			return math.max(0, 1 - math.abs(phase - 0.5) * 6)
		end
		for _, node in nodes do
			local distance = (eye - node.pos).Magnitude
			local active = not reduced and distance < reach and distance > 6
			if active then
				node.countdown -= dt
				if node.countdown <= 0 then
					node.glow:Emit(1)
					if surge(node.pos) > 0.24 then
						node.spark:Emit(1)
					end
					node.countdown = 0.64 - surge(node.pos) * 0.3
				end
			elseif node.active then
				node.glow:Clear()
				node.spark:Clear()
				node.countdown = 0
			end
			node.active = active
		end
		for _, link in links do
			local offset = eye - link.mid
			local distance = offset.Magnitude
			local active = quality > 0 and distance < reach and distance > 6 and (not reduced or link.weight >= 0.8)
			if link.tine then
				active = active and math.floor(clock * 2.6) % 4 == link.tine
			end
			if active then
				local crest = if reduced then 0 else surge(link.mid)
				local width = link.weight * (if reduced then 0.23 else 0.48 + 0.48 * crest)
				local halo = not reduced and (quality >= 1 or distance < 110)
				if not reduced or link.quality ~= quality then
					for i, bend in link.bends do
						local t = if reduced then 0 else clock * 3.6
						local kink = if i % 2 == 0 then 0.14 else -0.14
						local shift = up * (math.noise(link.seed + 0.32, i + 0.5, t) + kink)
							+ link.side * math.noise(i + 0.28, t, link.seed + 0.5)
						bend.pin.Position = bend.rest + shift * bend.amount * (if reduced then 4 else 8 + 3 * crest)
					end
				end
				for _, beam in link.beams do
					if not link.active or link.quality ~= quality then
						beam.core.Enabled = true
						beam.core.Transparency = if reduced then faint else lit
					end
					if beam.halo.Enabled ~= halo then
						beam.halo.Enabled = halo
					end
					if link.width ~= width then
						beam.core.Width0, beam.core.Width1 = width, width
						beam.halo.Width0, beam.halo.Width1 = width * 3.1, width * 3.1
					end
				end
				link.width = width
				link.countdown -= dt
				if not reduced and link.countdown <= 0 and (quality >= 1 or crest > 0.25) then
					local span = offset.Unit:Cross(link.axis).Magnitude
					if span > 0.42 and distance > link.length * 0.63 then
						link.arc.Size = NumberSequence.new(link.length * span * 0.41)
						link.arc:Emit(1)
					end
					link.countdown = 0.58 - crest * 0.32
				elseif reduced and link.quality ~= quality then
					link.arc:Clear()
				end
			elseif link.active then
				for _, beam in link.beams do
					beam.core.Enabled = false
					beam.halo.Enabled = false
				end
				link.arc:Clear()
				link.countdown = 0
			end
			link.active = active
			link.quality = quality
		end
	end
end
