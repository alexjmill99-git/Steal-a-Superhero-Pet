--!nonstrict
-- S42 Meridart: signature module for its tier III aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S42.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 1   CU.ChartRose laid over GP.Orbit, its north on the pet's forward; the two share the row's 2 /s
--   row 3   the Bloom behind the globe
--   row 4   chart dust along both wings (shoulder to wrist to tip) and both tail streamers, streaming back
--   row 5   the two streamer tips
--   row 6   under the breast
--   row 7   the globe between the tail roots: AK.OrbUV wearing CU.ChartSurface, tilted 20 degrees, one turn in 16 s
--   row 8   the brass meridian ring, upright round the globe through its poles
--   row 9   the two moons on tilted orbits of 0.26H and 0.34H, 2.5 s and 4 s a turn; every 4 s one of them skips 90
--           degrees of its orbit with an FB.Sparkle at each end
--   row 10  sparkles at the wingtips
--   row 11  the light at the globe
-- Tier III has no beat.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local UP = Vector3.yAxis
local TILT = math.rad(20) -- the globe's axial tilt, toward the pet's right
local SKIP_EVERY = 4

local function bone(ctx, name)
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local tail = bone(ctx, "TailFan")
	local body = bone(ctx, "Body")
	local wristL, wristR = bone(ctx, "WristL"), bone(ctx, "WristR")
	local wingL, wingR = bone(ctx, "WingL"), bone(ctx, "WingR")

	-- The tail roots: TailFan sits at the base of the streamers. The streamers run back to the rig's rear edge.
	local root = if tail then Kit.rest(ctx, tail) else Vector3.new(0, 0.35 * H, 0.2 * ctx.L)
	local rear = hi.Z
	-- Globe: between the tail roots, lifted so its lower edge clears the streamers' base.
	local globeAt = Vector3.new(root.X, root.Y + 0.17 * H, root.Z + 0.06 * H)
	d.globeAt = globeAt
	local globe = Kit.pivotAttachment(ctx, "AuraGlobe", globeAt, CFrame.Angles(0, 0, -TILT))
	ctx.sites[3] = { globe }
	ctx.sites[11] = { globe }
	ctx.sites[7] = { globe }
	ctx.sites[8] = { globe }
	ctx.sites[9] = { globe }
	d.globe = globe

	-- Streamer tips: the swallow's two outer tail feathers, splayed 0.12W either side at the rear edge.
	local tips = {}
	for _, s in { -1, 1 } do
		local at = Vector3.new(root.X + s * 0.12 * ctx.W, root.Y - 0.05 * H, rear - 0.04 * ctx.L)
		-- Pointing back: the attachment's +Y runs to the rear so "Top" emission streams behind.
		table.insert(tips, Kit.pivotAttachment(ctx, "AuraStreamerTip", at, CFrame.Angles(math.rad(90), 0, 0)))
	end
	ctx.sites[5] = tips

	-- Row 4: shoulder, wrist and wingtip on each side, plus the middle of each streamer, all streaming back.
	local back = CFrame.Angles(math.rad(90), 0, 0)
	local dust = {}
	local wingtips = {}
	for _, pair in { { wingL, wristL, lo.X }, { wingR, wristR, hi.X } } do
		local wing, wrist, edge = pair[1], pair[2], pair[3]
		if wing then
			table.insert(dust, Kit.boneAttachment(ctx, wing, "AuraWingDust", Vector3.zero, back))
		end
		if wrist then
			table.insert(dust, Kit.boneAttachment(ctx, wrist, "AuraWingDust", Vector3.zero, back))
			-- The tip lies past the wrist at the rig's side edge.
			local w = Kit.rest(ctx, wrist)
			local tip = Kit.boneAttachment(ctx, wrist, "AuraWingTip", Vector3.new(edge - w.X, 0, 0.1 * ctx.L), back)
			table.insert(dust, tip)
			table.insert(wingtips, tip)
		end
	end
	for _, s in { -1, 1 } do
		local at = Vector3.new(root.X + s * 0.07 * ctx.W, root.Y, (root.Z + rear) * 0.5)
		table.insert(dust, Kit.pivotAttachment(ctx, "AuraStreamerDust", at, back))
	end
	ctx.sites[4] = dust
	ctx.sites[10] = if #wingtips > 0 then wingtips else nil

	-- Row 6: under the breast, ahead of and below the body bone.
	if body then
		ctx.sites[6] = { Kit.boneAttachment(ctx, body, "AuraBreast", Vector3.new(0, -0.08 * H, -0.18 * ctx.L)) }
	end
end

-- A moon's offset in the globe attachment's frame: the same path as PetAura's MV.Orbit.
local function orbitOffset(s, t)
	local a = s.phase + t * math.pi * 2 / s.period
	return CFrame.Angles(math.rad(s.tilt or 0), 0, 0) * Vector3.new(math.cos(a) * s.radius, 0, math.sin(a) * s.radius)
end

-- The globe turns about its own (tilted) axis: one turn in the row's 16 s.
local function spin(period)
	return function(_s, t)
		return CFrame.Angles(0, t * math.pi * 2 / period, 0), 1, 1
	end
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H

	-- Row 1: the rose over the orbit print. GP.Orbit keeps 1 /s, the rose takes the other 1 /s.
	local rose = ctx.attachment(ctx.ground, "AuraChartRose", Vector3.zero)
	local e, opacity = ctx.emitter(1, "CU.ChartRose", rose)
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.Color = ColorSequence.new(ctx.palette.second)
	e.ZOffset = 0.05
	local total = ctx.layers[1].rate or 2
	for _, item in ctx.items(1) do
		item.rate = total * 0.5
	end
	d.rose = ctx.register(1, "emitter", e, { rate = total * 0.5, opacity = opacity })
	e:Emit(1)

	-- Row 4 streams back: a little speed along each attachment's +Y (the pet's rear).
	for _, item in ctx.items(4) do
		local inst = item.instance
		inst.EmissionDirection = Enum.NormalId.Top
		inst.Speed = NumberRange.new(0.12 * H, 0.22 * H)
		inst.SpreadAngle = Vector2.new(10, 10)
		inst.Drag = 1.5
	end
	for _, item in ctx.items(5) do
		item.instance.EmissionDirection = Enum.NormalId.Top
		item.instance.Speed = NumberRange.new(0.06 * H, 0.12 * H)
	end

	-- Row 7: the globe spins in 16 s about its tilted axis.
	ctx.movers["S42.Spin"] = spin(16)
	d.globeItem = ctx.items(7)[1]
	if d.globeItem then
		d.globeItem.mover = "S42.Spin"
	end
	-- Row 8: the meridian ring stands upright through the globe's poles (the torus lies in XZ: turn it about X
	-- so its plane holds the tilted axis), turning with the globe's tilt but not its spin.
	d.ring = ctx.items(8)[1]
	if d.ring then
		ctx.movers["S42.Meridian"] = function()
			return CFrame.Angles(math.rad(90), 0, 0), 1, 1
		end
		d.ring.mover = "S42.Meridian"
	end

	-- Row 9: two moons on their own radii and periods, orbit planes tilted 16 degrees off the globe's equator.
	local row = ctx.layers[9]
	local lengths = row.numbers and row.numbers.lengths or {}
	local seconds = row.numbers and row.numbers.seconds or {}
	local radii = { (lengths[1] and lengths[1].value or 0.26) * H, (lengths[2] and lengths[2].value or 0.34) * H }
	local periods = { seconds[1] or 2.5, seconds[2] or 4 }
	d.moons = {}
	for i, item in ctx.items(9) do
		item.state.radius = radii[i] or radii[1]
		item.state.period = periods[i] or periods[1]
		item.state.tilt = if i == 1 then 16 else -16
		item.state.phase = (i - 1) * math.pi * 0.7
		d.moons[i] = item
	end
	-- The skip sparkles: one emitter at the globe, moved to each end of a skip and burst there.
	-- Two emitters, one for each end, so a burst stays where it was made (emitters are locked to their anchor).
	d.sparks = {}
	for k = 1, 2 do
		local at = ctx.attachment(d.globe, "AuraMoonSkip", Vector3.zero)
		local se = ctx.emitter(9, "FB.Sparkle", at)
		se.Rate = 0
		se.Size = NumberSequence.new(0.06 * H)
		se.Speed = NumberRange.new(0)
		se.SpreadAngle = Vector2.new(0, 0)
		se.Lifetime = NumberRange.new(0.5, 0.6)
		se.LightEmission = 1
		d.sparks[k] = { e = se, at = at }
	end
	d.nextSkip = os.clock() + SKIP_EVERY
	d.skipWho = 1
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	-- Materials once the meshes load: the globe wears the map, the ring is brass, the moons glow pale.
	local g = d.globeItem
	if g and g.instance and not g.dressed then
		g.dressed = true
		g.instance.TextureID = ctx.texture("CU.ChartSurface")
		g.instance.Color = ctx.palette.main
		g.instance.Material = Enum.Material.SmoothPlastic
	end
	if d.ring and d.ring.instance and not d.ring.dressed then
		d.ring.dressed = true
		d.ring.instance.Material = Enum.Material.Metal
		d.ring.instance.Reflectance = 0.1
	end
	for _, m in d.moons or {} do
		if m.instance and not m.dressed then
			m.dressed = true
			m.instance.Material = Enum.Material.Neon
		end
	end
	-- Every 4 s one moon skips a quarter of its orbit: a sparkle where it leaves and where it lands.
	if d.moons and #d.moons > 0 and now >= d.nextSkip and f.visible and not f.penHeld then
		d.nextSkip = now + SKIP_EVERY
		local m = d.moons[d.skipWho]
		d.skipWho = d.skipWho % #d.moons + 1
		if m and m.instance and d.globe then
			local frame = d.globe.WorldCFrame
			local from = frame:PointToWorldSpace(orbitOffset(m.state, now))
			m.state.phase += math.pi * 0.5
			local to = frame:PointToWorldSpace(orbitOffset(m.state, now))
			if not f.reduced then
				for k, at in { from, to } do
					local sp = d.sparks[k]
					sp.at.WorldPosition = at
					Kit.emit(ctx, sp.e, 1)
				end
			end
		end
	end
	for _, sp in d.sparks or {} do
		sp.e.Transparency = NumberSequence.new(1 - f.strength)
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
