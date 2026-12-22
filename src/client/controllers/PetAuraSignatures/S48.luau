--!nonstrict
-- S48 Cometrail: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S48.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the under mist, the bloom, the ice dust, the shroud. This module places what they
-- cannot:
--   row 1   the frost fan (CU.FrostFan, 1.15R) always points away from the comet. Its apex sits at the body's edge on
--           the far side from the comet (the bake is a fan "from one corner"), so the streaks reach out past the
--           stoat instead of hiding under it. One print every 0.5 s (the row's 2 /s), turned to the comet's bearing
--   row 2   nine ice needles (MK.SpikeSingle, 0.2H) in the latest fan: each grows over 2 s and melts back over 2 s,
--           staggered, and stays where it rose in the pet's frame
--   row 6   ice dust at the tail tip and both forepaws
--   row 7   the front motes sit before the chest
--   row 8   the comet (AK.Icosa, 0.18H) on a Kepler ellipse round the body: near point 0.5R out, over the head at
--           1.2H; far point 1.4R behind the tail, lower at 0.7H; 6 s, fastest at the near point
--   row 9   two Beam tails rigid with the comet: the dust tail (ice) curves back along the orbit, the ion tail
--           (main) points straight away from the stoat. Both lengthen and brighten toward the near point, fade far
--   row 10  the warm sparkle at the comet head
--   row 11  ice motes along the comet path, from ten fixed points on the ellipse
--   row 12  the light rides the comet, 0.3 at the far point to 0.8 at the near point
-- Beat (9 s): the comet swings in to 0.35R (0.8 s); outburst (1.2 s): a FB.Steam jet in ice, both tails double, five
-- FB.Streak meteors cross behind the stoat at 1.2H, flash in second; it swings wide and dims (1.5 s). Reduced
-- Effects holds the outburst pose without the meteors. Everything is fixed in the pet's frame: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [1] = true, [11] = true }

local PERIOD = 6
local NEAR, FAR = 0.5, 1.4 -- R
local NEAR_BEAT = 0.35
local NEAR_Y, FAR_Y = 1.2, 0.7 -- H
local TAIL = 1.0 -- H
local SPIKE_CYCLE = 4
local PRINT_EVERY = 0.5

local function bone(ctx, name)
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == name then
			return b
		end
	end
end

-- Position on the orbit in the pivot frame, for mean anomaly m and near distance nearR (studs).
local function orbitPoint(d, m, nearR, farR)
	local a = (nearR + farR) * 0.5
	local e = (farR - nearR) / (farR + nearR)
	local E = m + e * math.sin(m) + 0.5 * e * e * math.sin(2 * m)
	local x = a * (math.cos(E) - e) -- toward the near point (forward)
	local z = a * math.sqrt(1 - e * e) * math.sin(E)
	local u = math.clamp((x + farR) / (nearR + farR), 0, 1) -- 1 at the near point
	return Vector3.new(z, 0, -x), u
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cz, d.lo, d.hi = cx, cz, lo, hi
	local g = ctx.ground
	d.fanAt = ctx.attachment(g, "AuraFan", Vector3.new(cx, 0, cz))
	-- Row 2: needle rests on the ground carrier, set each cycle.
	d.spikeAt = {}
	-- Row 6: tail tip and forepaws.
	local limbs = {}
	for _, n in { "TailArc", "FrontPawL", "FrontPawR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(limbs, b)
		end
	end
	if #limbs > 0 then
		ctx.sites[6] = limbs
	end
	-- Row 7: before the chest.
	ctx.sites[7] = { Kit.pivotAttachment(ctx, "AuraChest", Vector3.new(cx, 0.45 * H, lo.Z + 0.2 * ctx.L)) }
	-- The comet's moving anchor (rows 10 and 12 ride it).
	d.comet = Kit.pivotAttachment(ctx, "AuraComet", Vector3.new(cx, NEAR_Y * H, cz))
	ctx.sites[10] = { d.comet }
	ctx.sites[12] = { d.comet }
	-- Row 11: ten fixed points on the orbit.
	d.path = {}
	for k = 1, 10 do
		local p, u = orbitPoint({}, (k - 1) / 10 * math.pi * 2, NEAR * R, FAR * R)
		local y = (FAR_Y + (NEAR_Y - FAR_Y) * u) * H
		d.path[k] = Kit.pivotAttachment(ctx, "AuraCometPath", Vector3.new(cx, y, cz) + p)
	end
	-- Beat: the meteors' anchor, behind the stoat at 1.2H.
	d.meteorAt = Kit.pivotAttachment(ctx, "AuraMeteors", Vector3.new(cx - 0.8 * R, 1.2 * H, hi.Z + 0.3 * R))
end

local function tailBeam(ctx, name, a0, a1, colour, width)
	local beam = Instance.new("Beam")
	beam.Name = name
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.Color = ColorSequence.new(colour)
	beam.Width0, beam.Width1 = width, width * 0.2
	beam.FaceCamera = true
	beam.Segments = 12
	beam.LightEmission, beam.LightInfluence = 1, 0
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	beam.Parent = ctx.folder
	return beam
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	-- Row 1: the fan print, emitted by the signature.
	local row1 = ctx.layers[1]
	local e, opacity = ctx.emitter(1, "CU.FrostFan", d.fanAt)
	e.Texture = ctx.texture("CU.FrostFan")
	e.Rate = 0
	e.RotSpeed = NumberRange.new(0)
	d.fan = e
	ctx.register(1, "emitter", e, { rate = 0, opacity = opacity, mover = "MV.Ground", state = ctx.state(row1, 1, 1) })
	d.printDue = 0
	-- Row 2: needles placed each frame.
	d.spikes = ctx.items(2)
	for i, item in d.spikes do
		Kit.absolute(ctx, item)
		item.phase = (i - 1) / #d.spikes * SPIKE_CYCLE
		item.cycle = -1
	end
	-- Row 8: the comet.
	d.cometItem = ctx.items(8)[1]
	if d.cometItem then
		Kit.absolute(ctx, d.cometItem)
	end
	d.m = 0
	-- Row 9: the tails.
	local colours9 = ctx.colours(9)
	d.dustEnd = ctx.attachment(ctx.model.PrimaryPart, "AuraDustTail", Vector3.zero)
	d.ionEnd = ctx.attachment(ctx.model.PrimaryPart, "AuraIonTail", Vector3.zero)
	d.dust = tailBeam(ctx, "Aura09_DustTail", d.comet, d.dustEnd, colours9[1] or ctx.palette.ice, 0.16 * H)
	d.ion = tailBeam(ctx, "Aura09_IonTail", d.comet, d.ionEnd, colours9[2] or ctx.palette.main, 0.09 * H)
	d.dustItem = ctx.register(9, "beam", d.dust, { opacity = 1 })
	d.ionItem = ctx.register(9, "beam", d.ion, { opacity = 1 })
	-- Row 11: path motes, the row's rate shared.
	local row11 = ctx.layers[11]
	for k, a in d.path do
		local m, op = ctx.emitter(11, nil, a)
		m.Speed = NumberRange.new(0.02 * H)
		m.SpreadAngle = Vector2.new(180, 180)
		ctx.register(
			11,
			"emitter",
			m,
			{ rate = (row11.rate or 8) / #d.path, opacity = op, mover = "MV.Lock", state = ctx.state(row11, k, #d.path) }
		)
	end
	-- Row 12.
	d.light = ctx.items(12)[1]
	-- Beat pieces: the steam jet at the comet, the meteors behind.
	local jet = ctx.emitter(10, "FB.Steam", d.comet)
	jet.Name = "Aura10_OutburstJet"
	jet.Texture = ctx.texture("FB.Steam")
	jet.Color = ColorSequence.new(ctx.palette.ice)
	jet.Rate = 0
	jet.Size = NumberSequence.new(0.3 * H)
	jet.Speed = NumberRange.new(1.2 * H, 1.8 * H)
	jet.SpreadAngle = Vector2.new(10, 10)
	jet.EmissionDirection = Enum.NormalId.Front
	jet.Drag = 2
	d.jet = jet
	local meteors = ctx.emitter(10, "FB.Streak", d.meteorAt)
	meteors.Name = "Aura10_Meteors"
	meteors.Texture = ctx.texture("FB.Streak")
	meteors.Color = ColorSequence.new(ctx.palette.second, ctx.palette.core)
	meteors.Rate = 0
	meteors.Size = NumberSequence.new(0.35 * H)
	meteors.Orientation = Enum.ParticleOrientation.VelocityParallel
	meteors.Speed = NumberRange.new(3.5 * R, 4.5 * R)
	meteors.SpreadAngle = Vector2.new(6, 6)
	meteors.EmissionDirection = Enum.NormalId.Right
	meteors.Shape = Enum.ParticleEmitterShape.Box
	meteors.Lifetime = NumberRange.new(0.5)
	meteors.ZOffset = -1.5
	d.meteors = meteors
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.burst = nil, nil, nil
		if d.light and d.light.instance then
			d.light.instance.Color = ctx.palette.main
		end
		return
	end
	d.stage, d.p = i, p
	if i == 2 then
		if d.light and d.light.instance then
			d.light.instance.Color = ctx.palette.second
		end
		if not d.burst and not f.quiet then
			d.burst = true
			Kit.emit(ctx, d.jet, if f.reduced then 3 else 8)
			if not f.reduced then
				Kit.emit(ctx, d.meteors, 5)
			end
		end
	elseif d.light and d.light.instance then
		d.light.instance.Color = ctx.palette.main
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.fan then
		return
	end
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local H, R = ctx.H, ctx.R
	local pivot = ctx.model:GetPivot()
	-- The orbit: the near point swings in during the beat's anticipation and peak, out again in the decay.
	local nearR = NEAR * R
	local tails, dim = 1, 1
	if d.stage == 1 then
		nearR = (NEAR + (NEAR_BEAT - NEAR) * Kit.smooth(d.p)) * R
	elseif d.stage == 2 then
		nearR = NEAR_BEAT * R
		tails = 2
	elseif d.stage == 3 then
		nearR = (NEAR_BEAT + (NEAR - NEAR_BEAT) * Kit.smooth(d.p)) * R
		dim = 1 - 0.5 * math.sin(d.p * math.pi)
	end
	-- Swing in: over the anticipation the comet speeds round to its near point; otherwise Kepler pace.
	local rate = math.pi * 2 / PERIOD
	if d.stage == 1 then
		if not d.swingTo then
			local tau = math.pi * 2
			d.swingTo = tau * math.ceil(d.m / tau)
			if d.swingTo - d.m < 0.4 then
				d.swingTo += tau
			end
			d.swingRate = (d.swingTo - d.m) / math.max(0.1, 0.8 * (1 - (d.p or 0)))
		end
		d.m = math.min(d.swingTo, d.m + d.swingRate * dt)
	else
		if not d.stage then
			d.swingTo = nil
		end
		d.m += dt * rate * (if d.stage == 2 then 0.35 else 1)
	end
	local off, u = orbitPoint(d, d.m, nearR, FAR * R)
	local y = (FAR_Y + (NEAR_Y - FAR_Y) * u) * H
	local local_ = Vector3.new(d.cx, y, d.cz) + off
	local cometPos = pivot:PointToWorldSpace(local_)
	d.comet.WorldPosition = cometPos
	-- Velocity direction (for the dust tail's curve), from a point a moment ahead.
	local ahead = orbitPoint(d, d.m + 0.05, nearR, FAR * R)
	local vel = pivot:VectorToWorldSpace(ahead - off)
	vel = if vel.Magnitude > 1e-4 then vel.Unit else pivot.LookVector
	if d.cometItem and d.cometItem.instance then
		if not d.cometItem.styled then
			d.cometItem.styled = true
			d.cometItem.instance.Material = Enum.Material.Glass
			d.cometItem.instance.Reflectance = 0.1
		end
		d.cometItem.state.place = CFrame.new(cometPos) * CFrame.Angles(now * 0.9, now * 1.3, 0)
	end
	-- Row 9: the ion tail straight away from the stoat, the dust tail back along the orbit.
	local centre = pivot:PointToWorldSpace(Vector3.new(d.cx, 0.5 * H, d.cz))
	local away = cometPos - centre
	away = if away.Magnitude > 1e-4 then away.Unit else -pivot.LookVector
	local len = TAIL * H * (0.45 + 0.75 * u) * tails
	d.ionEnd.WorldPosition = cometPos + away * len
	d.dustEnd.WorldPosition = cometPos + (-vel * 0.75 + away * 0.25).Unit * len * 0.85
	local bright = (0.45 + 0.55 * u) * dim
	d.dustItem.opacity = math.clamp(0.25 + 0.7 * u, 0, 1) * dim
	d.ionItem.opacity = math.clamp(0.2 + 0.75 * u, 0, 1) * dim
	d.dust.Width0 = 0.16 * H * (if tails > 1 then 1.4 else 1)
	d.ion.Width0 = 0.09 * H * (if tails > 1 then 1.4 else 1)
	d.dust.Brightness, d.ion.Brightness = 1 + bright, 1 + bright
	-- Row 12: the light brightens at the near point.
	if d.light then
		d.light.brightness = (0.3 + 0.5 * u) * dim
	end
	-- The outburst jet points away from the stoat.
	d.comet.WorldCFrame = CFrame.lookAt(cometPos, cometPos + away)
	-- Row 1: the fan points away from the comet, its apex at the body's edge on that side.
	local flat = Vector3.new(off.X, 0, off.Z)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, 1)
	local edge = math.max(d.hi.X - d.cx, d.hi.Z - d.cz) * 0.55
	d.fanAt.Position = Vector3.new(d.cx, 0, d.cz) - flat * edge
	local bearing = math.deg(math.atan2(-flat.X, flat.Z))
	if f.visible ~= false then
		d.printDue -= dt * (f.strength or 1) * (f.density or 1)
		if d.printDue <= 0 then
			d.printDue += PRINT_EVERY
			d.fan.Rotation = NumberRange.new(bearing)
			Kit.emit(ctx, d.fan, 1)
			d.lastFlat = flat
			d.lastEdge = d.fanAt.Position
		end
	end
	-- Row 2: needles: each rises at a point in the latest fan and melts back, 2 s up, 2 s down.
	local fl = d.lastFlat or flat
	local side = Vector3.new(fl.Z, 0, -fl.X)
	for i, item in d.spikes do
		if item.instance then
			if not item.styled then
				item.styled = true
				item.instance.Material = Enum.Material.Glass
			end
			local t = (now + item.phase) / SPIKE_CYCLE
			local cycle = math.floor(t)
			if cycle ~= item.cycle then
				item.cycle = cycle
				local a = math.rad(-50 + 100 * ((i * 0.618034 + cycle * 0.37) % 1))
				local r = (0.15 + 0.3 * ((i * 0.381966 + cycle * 0.21) % 1)) * 1.15 * R
				local dir = fl * math.cos(a) - side * math.sin(a)
				item.rest = (d.lastEdge or d.fanAt.Position) - dir * r
				item.lean = CFrame.Angles(math.rad(-25 * math.cos(a)), 0, math.rad(25 * math.sin(a)))
			end
			local k = t - cycle
			local grow = if k < 0.5 then Kit.smooth(k / 0.5) else Kit.smooth((1 - k) / 0.5)
			item.state.k = math.max(0.02, grow)
			item.state.a = if grow > 0.03 then 1 else 0
			item.state.place = ctx.ground.CFrame * CFrame.new(item.rest) * item.lean
		end
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
