--!nonstrict
-- S41 Moonphase: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S41.md (rows arrive from PetAuraCatalog).
--
-- The generic builders make the tide print, the under mist, the back bloom and the shroud. This module places what
-- they cannot:
--   row 2   eight small moons (AK.Disc, flat) round the rim of the print, at 1.15R (the design's ground print
--           radius), lit one after another for 1 s each
--   row 3   on the beat, a ring wave (FB.RingThin) leaves the print and rises 0.3H
--   rows 5, 8   the nose-fin glints and mist sit on the two cephalic lobes (LobeL, LobeR)
--   row 7   the silver mist runs from 4 emitters over the whole disc (body, both wing panels, head). Every 4 s its
--           ZOffset flips so it passes in front of the ray, then behind: the intangibility. In front it is held to
--           55% opacity so the face stays readable (design 4.6)
--   row 9   the front sparkle sits under the mouth
--   row 10  the moon: an AK.Disc plate in second, turned to the camera, 0.8H above the back, with CU.MoonPhases on
--           its face (core): one phase per second through the eight, bobbing 0.05H over 5 s
--   row 11  two water ribbons orbit the body at 0.3H and 0.9H, 1.0R out, 12 s, opposite ways, lying along the orbit
--   rows 12, 13  the sparkle orbit and the light ride the moon
-- Beat (9 s): the moon fills to full (0.8 s); full moon: the ray goes 60% transparent, the body mist doubles and a
-- column of thin core strands rises round it (1.5 s); new moon and a dim to 30% (1 s), then everything returns.
-- Reduced Effects holds the full-moon pose. Every piece is fixed in the pet's frame: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = { [3] = true }

local FLIP = 4
local FRONT_OPACITY = 0.55
local CARD = 0.7 -- H: the moon card; the baked moon fills 0.86 of the cell
local PHASE_CELLS = { 0, 8, 16, 24, 32, 40, 48, 56 }

local function bone(ctx, name)
	for _, b in ctx.model:GetDescendants() do
		if b:IsA("Bone") and b.Name == name then
			return b
		end
	end
end

function Sig.prepare(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	local lo, hi = Kit.bounds(ctx)
	local cx, cz = (lo.X + hi.X) * 0.5, (lo.Z + hi.Z) * 0.5
	d.cx, d.cz = cx, cz
	local g = ctx.ground
	-- Row 2: the rim moons on the ground carrier.
	local rim = {}
	for i = 1, 8 do
		local a = (i - 1) / 8 * math.pi * 2
		rim[i] = ctx.attachment(
			g,
			"AuraRimMoon",
			Vector3.new(cx + math.sin(a) * 1.15 * R, 0.03 * H, cz - math.cos(a) * 1.15 * R)
		)
	end
	ctx.sites[2] = rim
	d.rimSites = rim
	-- Row 3: the ring wave's anchor on the print.
	d.waveAt = ctx.attachment(g, "AuraWave", Vector3.new(cx, 0.02 * H, cz))
	-- Rows 5, 8: the cephalic lobes.
	local lobes = {}
	for _, n in { "LobeL", "LobeR" } do
		local b = bone(ctx, n)
		if b then
			table.insert(lobes, b)
		end
	end
	if #lobes > 0 then
		ctx.sites[5] = lobes
		ctx.sites[8] = lobes
	end
	-- Row 7: four emitters over the disc.
	local body = { ctx.bodyBox }
	for _, n in { "FinOuterL", "FinOuterR", "Head" } do
		local b = bone(ctx, n)
		if b then
			table.insert(body, b)
		end
	end
	ctx.sites[7] = body
	-- Row 9: under the mouth.
	local head = bone(ctx, "Head")
	local hp = if head then Kit.rest(ctx, head) else Vector3.new(cx, 0.3 * H, lo.Z + 0.3 * ctx.L)
	ctx.sites[9] = {
		Kit.pivotAttachment(
			ctx,
			"AuraMouth",
			Vector3.new(hp.X, math.max(0.05 * H, hp.Y - 0.12 * H), lo.Z + 0.12 * ctx.L)
		),
	}
	-- Row 10: the moon's rest centre, 0.8H above the back.
	local back = bone(ctx, "Body")
	local bp = if back then Kit.rest(ctx, back) else Vector3.new(cx, 0.35 * H, cz)
	-- 0.8H above the top of the back (the skin's top), so the moon clears the disc and the name label.
	-- Kept under the 1.8H height cap with the card's top half (0.35H) included.
	d.moonRest = Vector3.new(bp.X, math.min(hi.Y + 0.8 * H, 1.38 * H), bp.Z)
	d.moon = Kit.pivotAttachment(ctx, "AuraMoon", d.moonRest)
	ctx.sites[12] = { d.moon }
	ctx.sites[13] = { d.moon }
	-- Row 11: ribbons orbit round the body centre.
	d.orbitCentre = Vector3.new(cx, 0, cz)
end

function Sig.build(ctx)
	local d = ctx.data
	local H, R = ctx.H, ctx.R
	-- Row 2: rim moons lie flat; lit in turn.
	d.rimItems = ctx.items(2)
	-- Row 3: the ring wave.
	local wave = ctx.emitter(3, "FB.RingThin", d.waveAt)
	wave.Rate = 0
	wave.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	wave.EmissionDirection = Enum.NormalId.Top
	wave.Speed = NumberRange.new(0.3 * H / 0.9)
	wave.Drag = 0
	wave.Lifetime = NumberRange.new(0.9)
	wave.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, math.min(9, 0.5 * R)),
		NumberSequenceKeypoint.new(1, math.min(9, 1.15 * R)),
	})
	wave.Rotation = NumberRange.new(0)
	d.wave = wave
	ctx.register(
		3,
		"emitter",
		wave,
		{ rate = 0, opacity = 1, mover = "MV.Lock", state = ctx.state(ctx.layers[3], 1, 1) }
	)
	-- Row 7: the mist emitters; their resting ZOffset (behind) is kept to flip.
	d.mist = {}
	for _, item in ctx.items(7) do
		table.insert(d.mist, { item = item, back = item.instance.ZOffset, opacity = item.opacity })
	end
	d.flipFront = false
	-- Row 10: the moon card over the disc.
	d.disc = ctx.items(10)[1]
	if d.disc then
		Kit.absolute(ctx, d.disc)
		d.disc.opacity = 0.75
	end
	d.card = Kit.card(ctx, {
		name = "Aura10_MoonPhases",
		texture = ctx.texture("CU.MoonPhases"),
		size = CARD * H,
		adornee = d.moon,
		colour = ctx.palette.core,
		brightness = 1.6,
	})
	d.card.gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- The card sits a hair toward the camera from the disc.
	d.card.gui.StudsOffsetWorldSpace = Vector3.zero
	d.phase = 0
	-- Row 11: the two ribbons.
	d.ribbons = ctx.items(11)
	for i, item in d.ribbons do
		Kit.absolute(ctx, item)
		item.h = if i == 1 then 0.3 * H else 0.9 * H
		item.dir = if i == 1 then 1 else -1
		item.a0 = (i - 1) * math.pi
	end
	-- Beat: the strand column (peak only).
	local column = ctx.emitter(7, "FB.Strand", ctx.bodyBox)
	column.Name = "Aura07_StrandColumn"
	column.Texture = ctx.texture("FB.Strand")
	column.Color = ColorSequence.new(ctx.palette.core)
	column.Shape = Enum.ParticleEmitterShape.Box
	column.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	column.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	column.SpreadAngle = Vector2.new(0, 0)
	column.Orientation = Enum.ParticleOrientation.VelocityParallel
	column.Size = NumberSequence.new(math.min(9, 0.9 * H))
	column.Squash = NumberSequence.new(1.6) -- about 20% of the cell's width
	column.Speed = NumberRange.new(0.6 * H, 0.9 * H)
	column.EmissionDirection = Enum.NormalId.Top
	column.LightEmission = 1
	column.Lifetime = NumberRange.new(0.9)
	column.ZOffset = -0.5
	-- Registered so the budget and Reduced Effects scale it; it runs only at the full moon (beatRate 1).
	d.column = ctx.register(
		7,
		"emitter",
		column,
		{ rate = 20, opacity = 1, mover = "MV.Lock", state = ctx.state(ctx.layers[7], 1, 1) }
	)
	d.column.beatRate = 0
	d.skin = ctx.model.PrimaryPart
	d.skinT = d.skin.Transparency
end

local function restore(ctx)
	local d = ctx.data
	if d.skin and d.skin.Parent then
		d.skin.Transparency = d.skinT or 0
	end
	if d.column then
		d.column.beatRate = 0
	end
	for _, m in d.mist or {} do
		m.item.beatRate = nil
	end
	d.stage, d.p = nil, nil
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		restore(ctx)
		return
	end
	d.stage, d.p = i, p
	if i == 2 then
		if d.skin then
			d.skin.Transparency = 0.6
		end
		for _, m in d.mist do
			m.item.beatRate = 2
		end
		if d.column then
			d.column.beatRate = 1
		end
		if not d.waveDone then
			d.waveDone = true
			Kit.emit(ctx, d.wave, if f.reduced then 1 else 2)
		end
	else
		if d.skin then
			d.skin.Transparency = d.skinT or 0
		end
		for _, m in d.mist do
			m.item.beatRate = nil
		end
		if d.column then
			d.column.beatRate = 0
		end
		if i == 1 then
			d.waveDone = false
		end
	end
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.card then
		return
	end
	if d.stage and not ctx.beating() then
		restore(ctx)
	end
	local H = ctx.H
	local pivot = ctx.model:GetPivot()
	local cam = workspace.CurrentCamera
	-- Row 2: the rim moons light one after another, 1 s each.
	local lit = math.floor(now) % 8 + 1
	for i, item in d.rimItems do
		if item.instance then
			if not item.styled then
				item.styled = true
				item.instance.Material = Enum.Material.Neon
				item.baseOpacity = item.opacity
			end
			item.opacity = if i == lit then 1 else 0.3
		end
	end
	-- Row 7: the intangibility flip.
	local front = math.floor(now / FLIP) % 2 == 1
	for _, m in d.mist do
		local e = m.item.instance
		if front then
			e.ZOffset = 0.6
			m.item.opacity = math.min(m.opacity, FRONT_OPACITY)
		else
			e.ZOffset = m.back
			m.item.opacity = m.opacity
		end
	end
	-- Row 10: phase and placement.
	local frame
	if d.stage == 1 then
		-- Fill toward full from wherever the moon is.
		local from = d.fillFrom or PHASE_CELLS[d.phase + 1]
		d.fillFrom = from
		frame = from + (32 - from) * Kit.smooth(d.p or 0)
	elseif d.stage == 2 or (d.stage == 3 and f.reduced) then
		frame = 32
	elseif d.stage == 3 then
		frame = 0
		d.phase = 0
	else
		d.fillFrom = nil
		d.phase = math.floor(now) % 8
		frame = PHASE_CELLS[d.phase + 1]
	end
	d.card.set(frame)
	local bob = math.sin(now * math.pi * 2 / 5) * 0.05 * H
	local centre = pivot:PointToWorldSpace(d.moonRest + Vector3.new(0, bob, 0))
	-- The ray swims above the floor: hold the moon's top (centre + 0.35H) under the 1.8H cap measured from the floor.
	if f.groundY and not ctx.beating() then
		local over = centre.Y - (f.groundY + 1.42 * H)
		if over > 0 then
			centre -= Vector3.new(0, over, 0)
		end
	end
	d.moon.WorldPosition = centre
	d.card.alpha(f.strength or 1)
	if d.disc and d.disc.instance then
		local toward = if cam then (cam.CFrame.Position - centre) else pivot.LookVector
		toward = if toward.Magnitude > 0.01 then toward.Unit else Vector3.zAxis
		-- AK.Disc lies in XZ: its Y axis faces the camera; set it a hair behind the card.
		local look = CFrame.lookAt(centre - toward * 0.04 * H, centre - toward * 0.04 * H + toward)
		d.disc.state.place = look * CFrame.Angles(math.rad(90), 0, 0)
		d.disc.state.k = 0.92 -- a rim of the plate shows round the baked moon (0.86 of the card)
	end
	-- Row 11: ribbons lie along their orbit, 1.15R out (sheet 1.0R; moved out to clear the face).
	local c = pivot:PointToWorldSpace(d.orbitCentre)
	for _, item in d.ribbons do
		if item.instance then
			if not item.styled then
				item.styled = true
				-- A narrow water band (45% of the mesh's width), clear of the face; neon read as a white card.
				item.instance.Material = Enum.Material.Glass
				item.size = Vector3.new(item.size.X * 0.45, item.size.Y, item.size.Z)
				item.shownScale = -1
			end
			local a = item.a0 + item.dir * now * math.pi * 2 / 12
			local radial = pivot:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a)))
			local tangent = pivot:VectorToWorldSpace(Vector3.new(-math.sin(a), 0, math.cos(a))) * item.dir
			local at = c + radial * 1.15 * ctx.R + Vector3.yAxis * item.h -- 1.15R: clears the nose fins
			-- Ribbon length runs along +Y: point Y along the tangent, its face out from the body.
			item.state.place = CFrame.fromMatrix(at - tangent * ctx.R * 0.5, radial, tangent) -- face up: a thin band from the follow camera
		end
	end
end

function Sig.destroy(ctx)
	restore(ctx)
	if ctx.data.card then
		ctx.data.card.destroy()
	end
	table.clear(ctx.data)
end

return Sig
